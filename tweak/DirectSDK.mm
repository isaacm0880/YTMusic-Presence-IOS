#import "DirectArtwork.h"
#import "DirectSDK.h"
#import "DirectID.h"
#import "DirectABI.h"
#import "DirectPresencePolicy.h"
#import <UIKit/UIKit.h>
#import <Security/Security.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <string.h>

static NSString * const IDKey = @"MMP3DiscordApplicationID";
static NSString *status = @"Not initialized";
static NSString *sdkVersion = @"Not loaded";
static NSString *loaderStatus = @"Press Initialize to load SDK";
static NSString *swiftRuntimeStatus = @"Not checked";
static NSString *operation = @"None";
static NSString *lastResult = @"None";
static NSString *authTiming = @"Not attempted";
static NSTimeInterval authStartedAt;
static NSUInteger authStartBackgroundPumps, authAttempts;
static NSUInteger foregroundPumps, backgroundPumps;
static NSDate *lastBackgroundPump;
static BOOL sessionActive;
static BOOL liveEnabled;
static NSUInteger liveAcknowledged, liveFailures;
static NSString *liveStatus = @"Off";
static NSString *keychainStatus = @"Not checked";
static NSString *artStatus = @"No artwork requested";
static NSString *AppID(void) { return [NSUserDefaults.standardUserDefaults stringForKey:IDKey] ?: @""; }
static NSString *ConsentKey(void) { return [@"MMP4DirectEnabled." stringByAppendingString:AppID()]; }
static BOOL WantsLive(void) { return [NSUserDefaults.standardUserDefaults boolForKey:ConsentKey()]; }
static void SetConsent(BOOL enabled) { [NSUserDefaults.standardUserDefaults setBool:enabled forKey:ConsentKey()]; }
BOOL MMPDirectValidID(NSString *value) {
    return [value isKindOfClass:NSString.class] && value.length > 0 &&
        [value canBeConvertedToEncoding:NSASCIIStringEncoding] &&
        [value rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound &&
        MMPParseAppID(value.UTF8String, NULL);
}
static BOOL SchemeDeclared(NSString *scheme) {
    id types = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleURLTypes"];
    if (![types isKindOfClass:NSArray.class]) return NO;
    for (id item in types) {
        if (![item isKindOfClass:NSDictionary.class]) continue;
        id schemes=item[@"CFBundleURLSchemes"];
        if (![schemes isKindOfClass:NSArray.class]) continue;
        for (id s in schemes)
            if ([s isKindOfClass:NSString.class] && [s caseInsensitiveCompare:scheme]==NSOrderedSame) return YES;
    }
    return NO;
}
NSString *MMPDirectReport(void) {
    NSString *idValue=AppID();
    BOOL valid=MMPDirectValidID(idValue);
    NSString *scheme=valid ? [@"discord-" stringByAppendingString:idValue] : @"";
    return [NSString stringWithFormat:
        @"\n--- Direct Discord (experimental) ---\nSDK build: %@\nApplication ID: %@\n"
        "SDK version: %@\nLoader: %@\nSwift CoreMedia runtime: %@\nOAuth callback scheme: %@\nGuest plist declares callback: %@\n"
        "Discord query scheme declared: %@\n"
        "SDK status: %@\nLast SDK operation: %@\nLast SDK result: %@\nLive music sharing: %@\nAuto-start enabled: %@\nSaved login: %@\nDiscord artwork: %@\nLive updates acknowledged: %lu\nLive updates failed: %lu\nAuthorization attempts: %lu\nAuthorization timing: %@\n"
        "SDK foreground pumps: %lu\nSDK background pumps: %lu\nLast background pump: %@\n"
        "Plist declaration does not prove iOS/LiveContainer routes callbacks. No auth codes or tokens logged.\n",
        @"Runtime SDK adapter (1.11.25943)",
        valid ? idValue : @"Not configured", sdkVersion, loaderStatus, swiftRuntimeStatus, valid ? scheme : @"Not configured",
        valid ? (SchemeDeclared(scheme) ? @"Yes" : @"No") : @"Unknown",
        [[NSBundle.mainBundle objectForInfoDictionaryKey:@"LSApplicationQueriesSchemes"] isKindOfClass:NSArray.class] &&
        [[NSBundle.mainBundle objectForInfoDictionaryKey:@"LSApplicationQueriesSchemes"] containsObject:@"discord"] ? @"Yes" : @"No",
        status, operation, lastResult, liveStatus, WantsLive()?@"Yes":@"No", keychainStatus, artStatus, (unsigned long)liveAcknowledged, (unsigned long)liveFailures, (unsigned long)authAttempts, authTiming, (unsigned long)foregroundPumps, (unsigned long)backgroundPumps, lastBackgroundPump ?: @"none"];
}
BOOL MMPDirectSessionActive(void) { return sessionActive; }
BOOL MMPDirectLiveEnabled(void) { return liveEnabled; }

// SDK session and callbacks are driven on the main thread. Credentials only in Keychain.
static MMPDiscordAPI api;
static void *sdkHandle;
static Discord_Client client;
static Discord_AuthorizationCodeVerifier verifier;
static bool verifierValid, initialized, ready, attempted, authPending, publishing, clearAfterPublish;
static uint64_t initializedID;
static uintptr_t generation;
static NSTimer *pump;
static bool activityMayExist, liveRequest, failedLive, clearOnReady;
static NSString *lastSignature;
static MMPPresenceTimes lastTimes;
static double lastLiveAttempt;
static NSDictionary *session;
static bool tokenBusy, restored, disconnectAfterPublish;
static double nextRestore, nextRefresh, retryConnection;
static unsigned reconnects;
BOOL MMPDirectRequested(void) { return WantsLive(); }
NSString *MMPDirectSummary(void) {
    if (authPending) return @"Waiting for Discord approval";
    if (!WantsLive()) return !sessionActive && ![operation isEqual:@"None"] ? operation : @"Sharing off";
    if (!sessionActive) return operation;
    if (retryConnection) return @"Offline · waiting to reconnect";
    if (!ready) return @"Connecting to Discord…";
    if ([keychainStatus containsString:@"failed"] || [keychainStatus containsString:@"No usable"]) return keychainStatus;
    return liveStatus;
}
static NSDictionary *SessionQuery(void) {
    return @{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
             (__bridge id)kSecAttrService:@"uk.sac.ytmusicpresence.discord.v1",
             (__bridge id)kSecAttrAccount:AppID()};
}
static NSString *TokenString(Discord_String value) {
    if (!value.ptr || !value.size || value.size>65536) return nil;
    return [[NSString alloc] initWithBytes:value.ptr length:value.size encoding:NSUTF8StringEncoding];
}
static BOOL ValidSession(NSDictionary *value) {
    return [value isKindOfClass:NSDictionary.class] &&
        [value[@"access"] isKindOfClass:NSString.class] && [value[@"access"] length] &&
        [value[@"refresh"] isKindOfClass:NSString.class] && [value[@"refresh"] length] &&
        [value[@"expires"] isKindOfClass:NSNumber.class] && isfinite([value[@"expires"] doubleValue]);
}
static NSDictionary *ReadSession(void) {
    NSMutableDictionary *q=[SessionQuery() mutableCopy];
    q[(__bridge id)kSecReturnData]=@YES; q[(__bridge id)kSecMatchLimit]=(__bridge id)kSecMatchLimitOne;
    CFTypeRef result=NULL;
    OSStatus code=SecItemCopyMatching((__bridge CFDictionaryRef)q,&result);
    NSData *data=CFBridgingRelease(result);
    if (code!=errSecSuccess) { keychainStatus=[NSString stringWithFormat:@"Read status %d",(int)code]; return nil; }
    NSDictionary *value=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (!ValidSession(value)) { keychainStatus=@"Invalid saved session"; return nil; }
    keychainStatus=@"Saved login found"; return value;
}
static void SaveSession(void) {
    if (!ValidSession(session)) { keychainStatus=@"No usable refresh token"; return; }
    NSData *data=[NSJSONSerialization dataWithJSONObject:session options:0 error:NULL];
    if (!data) return;
    NSDictionary *attrs=@{(__bridge id)kSecValueData:data};
    OSStatus code=SecItemUpdate((__bridge CFDictionaryRef)SessionQuery(),(__bridge CFDictionaryRef)attrs);
    if (code==errSecItemNotFound) {
        NSMutableDictionary *q=[SessionQuery() mutableCopy];
        [q addEntriesFromDictionary:attrs];
        q[(__bridge id)kSecAttrAccessible]=(__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
        code=SecItemAdd((__bridge CFDictionaryRef)q,NULL);
    }
    keychainStatus=code==errSecSuccess?@"Saved in Keychain":[NSString stringWithFormat:@"Save failed (%d); session only",(int)code];
}
static void ForgetSession(void) {
    session=nil;
    OSStatus code=SecItemDelete((__bridge CFDictionaryRef)SessionQuery());
    keychainStatus=(code==errSecSuccess||code==errSecItemNotFound)?@"Login forgotten":[NSString stringWithFormat:@"Delete status %d",(int)code];
}
static Discord_String Borrow(const char *v);
static void StartLive(void) {
    liveEnabled=YES; liveStatus=@"Enabled · waiting for playback";
    lastSignature=nil; lastTimes={}; lastLiveAttempt=0; failedLive=false;
}

static bool IsSDKName(NSString *path) {
    NSString *name=path.lastPathComponent;
    return [name isEqualToString:@"discord_partner_sdk.dylib"] || [name isEqualToString:@"discord_partner_sdk.dylib.disabled"] || [name isEqualToString:@"discord_partner_sdk"];
}
// The vendor SDK depends on @rpath/libswiftCoreMedia.dylib. Guest apps
// may omit the system Swift runpath. Load Apple's existing runtime from
// its absolute system location before trying the SDK. Keep the handle alive.
// No third-party runtime is downloaded, copied, or patched.
static void *swiftCoreMediaHandle;
static void PrepareSwiftRuntime(void) {
    if (swiftCoreMediaHandle) return;
    dlerror();
    swiftCoreMediaHandle=dlopen("/usr/lib/swift/libswiftCoreMedia.dylib",RTLD_NOW|RTLD_LOCAL);
    if (swiftCoreMediaHandle) {
        swiftRuntimeStatus=@"Loaded system libswiftCoreMedia";
    } else {
        const char *error=dlerror();
        swiftRuntimeStatus=error ? [NSString stringWithUTF8String:error] : @"System Swift runtime load failed";
    }
}
static void *OpenSDK(void) {
    PrepareSwiftRuntime();
    // First check actual loaded images, not arbitrary caller-supplied paths.
    for (uint32_t i=0;i<_dyld_image_count();++i) {
        const char *p=_dyld_get_image_name(i);
        NSString *path=p ? [NSString stringWithUTF8String:p] : nil;
        if (IsSDKName(path)) {
            void *h=dlopen(p,RTLD_LAZY|RTLD_LOCAL|RTLD_NOLOAD);
            if (h) { loaderStatus=@"SDK image already loaded"; return h; }
        }
    }
    Dl_info location={};
    NSMutableArray<NSString *> *paths=[NSMutableArray new];
    if (dladdr((const void *)&MMPDirectInitialize,&location) && location.dli_fname) {
        NSString *parent=[[NSString stringWithUTF8String:location.dli_fname] stringByDeletingLastPathComponent];
        if (parent.length) {
            // LiveContainer skips .disabled entries in TweakLoader but still
            // signs disabled dylib files. Use this explicitly opted-in SDK
            // dependency only here, after loading the system Swift runtime.
            // Do not rename, patch, sign, or otherwise change the SDK file.
            [paths addObject:[parent stringByAppendingPathComponent:@"discord_partner_sdk.dylib.disabled"]];
            [paths addObject:[parent stringByAppendingPathComponent:@"discord_partner_sdk.dylib"]];
            [paths addObject:[parent stringByAppendingPathComponent:@"discord_partner_sdk.framework/discord_partner_sdk"]];
        }
    }
    NSString *frameworks=NSBundle.mainBundle.privateFrameworksPath;
    if (frameworks.length) [paths addObject:[frameworks stringByAppendingPathComponent:@"discord_partner_sdk.framework/discord_partner_sdk"]];
    BOOL found=NO;
    for (NSString *p in paths) {
        if (![NSFileManager.defaultManager fileExistsAtPath:p]) continue;
        found=YES;
        dlerror();
        void *h=dlopen(p.fileSystemRepresentation,RTLD_NOW|RTLD_LOCAL);
        if (h) { loaderStatus=[p hasSuffix:@".dylib.disabled"] ? @"Deferred SDK loaded after Swift runtime" : @"SDK image loaded (legacy layout)"; return h; }
        const char *err=dlerror();
        loaderStatus=err ? [NSString stringWithUTF8String:err] : @"dlopen failed";
    }
    if (!found) loaderStatus=@"Install Discord Social SDK 1.11.25943 beside the tweak. See SETUP.md, then turn off the SDK switch.";
    return NULL;
}
static BOOL BindSDK(void) {
    if (sdkHandle) return YES;
    void *h=OpenSDK();
    if (!h) return NO;
    MMPDiscordAPI candidate={};
#define RESOLVE(ret,name,args) candidate.name=reinterpret_cast<decltype(candidate.name)>(dlsym(h,#name)); if (!candidate.name) { loaderStatus=[@"Missing SDK symbol: " stringByAppendingString:@#name]; dlclose(h); return NO; }
    MMP_SDK_FUNCTIONS(RESOLVE)
#undef RESOLVE
    int major=candidate.Discord_Client_GetVersionMajor(),minor=candidate.Discord_Client_GetVersionMinor(),patch=candidate.Discord_Client_GetVersionPatch();
    sdkVersion=[NSString stringWithFormat:@"%d.%d.%d",major,minor,patch];
    if (major!=1 || minor!=11 || patch!=25943) { loaderStatus=@"Unsupported SDK version; expected 1.11.25943"; dlclose(h); return NO; }
    api=candidate; sdkHandle=h;
    loaderStatus=[NSString stringWithFormat:@"All required symbols resolved · %@",loaderStatus];
    return YES;
}
static void DropVerifier(void) {
    if (verifierValid) { api.Discord_AuthorizationCodeVerifier_Drop(&verifier); verifier={}; verifierValid=false; }
}
// Only classify the message in memory. Never print the SDK text, response
// body, URL, token, verifier, or authorization code in diagnostics.
static NSString *ErrorCategory(Discord_String value) {
    if (!value.ptr || !value.size || value.size>16384) return @"No classified message";
    NSString *s=[[NSString alloc] initWithBytes:value.ptr length:value.size encoding:NSUTF8StringEncoding].lowercaseString;
    if ([s containsString:@"invalid_scope"] || [s containsString:@"scope"]) return @"Scope";
    if ([s containsString:@"redirect"] || [s containsString:@"callback"] || [s containsString:@"scheme"]) return @"Redirect / callback";
    if ([s containsString:@"public client"] || [s containsString:@"invalid_client"]) return @"Client configuration";
    if ([s containsString:@"presentation"] || [s containsString:@"window"]) return @"UI presentation";
    if ([s containsString:@"cancel"] || [s containsString:@"abort"]) return @"Cancelled / aborted";
    if ([s containsString:@"denied"] || [s containsString:@"forbidden"]) return @"Denied";
    if ([s containsString:@"browser"] || [s containsString:@"authentication session"]) return @"Browser authentication";
    if ([s containsString:@"network"] || [s containsString:@"timeout"]) return @"Network / timeout";
    if ([s containsString:@"not supported"] || [s containsString:@"unsupported"]) return @"Unsupported";
    return @"Other (details withheld)";
}
static bool ResultOK(Discord_ClientResult *r,NSString *stage,bool current) {
    if (!r) { if (current) lastResult=[stage stringByAppendingString:@": no SDK result"]; return false; }
    Discord_ClientResult owned=*r;
    bool ok=api.Discord_ClientResult_Successful(&owned);
    if (current) {
        int type=(int)api.Discord_ClientResult_Type(&owned);
        int code=api.Discord_ClientResult_ErrorCode(&owned);
        int http=(int)api.Discord_ClientResult_Status(&owned);
        Discord_String message={};
        if (!ok) api.Discord_ClientResult_Error(&owned,&message);
        NSString *category=ok ? @"Success" : ErrorCategory(message);
        lastResult=[NSString stringWithFormat:@"%@: %@; error type %d, code %d, HTTP %d; %@",stage,ok?@"OK":@"Failed",type,code,http,category];
        if (message.ptr) api.Discord_Free(message.ptr);
    }
    api.Discord_ClientResult_Drop(&owned);
    return ok;
}
static void ReleaseString(Discord_String s) { if (s.ptr) api.Discord_Free(s.ptr); }
static void FreeNoop(void *p) { (void)p; }
static void *Context(void) { return reinterpret_cast<void *>(generation); }
static bool IsCurrent(void *p) { return reinterpret_cast<uintptr_t>(p)==generation && sessionActive; }
static void StatusChanged(Discord_Client_Status s,Discord_Client_Error e,int32_t detail,void *p) {
    (void)p;
    bool wasReady=ready;
    ready=sessionActive && s==Discord_Client_Status_Ready;
    if (ready) reconnects=0;
    retryConnection=0;
    if (s==Discord_Client_Status_Disconnected && sessionActive && ValidSession(session) && !authPending && !tokenBusy) {
        retryConnection=NSProcessInfo.processInfo.systemUptime+MIN(120u,5u << MIN(reconnects,5u));
        ++reconnects;
    }
    if (wasReady && !ready) { lastSignature=nil; if (liveEnabled) liveStatus=@"Waiting for connection"; }
    status=ready ? @"Ready (authenticated)" : [NSString stringWithFormat:@"Status %d, error %d, detail %d",(int)s,(int)e,(int)detail];
}
static void StartPump(void) {
    if (pump) return;
    pump=[NSTimer timerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *t) {
        (void)t;
        if (UIApplication.sharedApplication.applicationState==UIApplicationStateBackground) { backgroundPumps++; lastBackgroundPump=NSDate.date; }
        else foregroundPumps++;
        api.Discord_RunCallbacks();
    }];
    [NSRunLoop.mainRunLoop addTimer:pump forMode:NSRunLoopCommonModes];
}
void MMPDirectInitialize(void) {
    uint64_t appID=0;
    if (!MMPDirectValidID(AppID()) || !MMPParseAppID(AppID().UTF8String,&appID)) { operation=@"Configure a valid application ID first"; return; }
    if (initialized) { operation=appID==initializedID ? @"SDK already initialized" : @"Relaunch to change application ID"; return; }
    if (!BindSDK()) { status=@"SDK unavailable"; operation=loaderStatus; return; }
    api.Discord_Client_Init(&client);
    if (!client.opaque) { status=@"SDK client initialization failed"; return; }
    initialized=true; initializedID=appID;
    api.Discord_Client_SetApplicationId(&client,appID);
    api.Discord_Client_SetStatusChangedCallback(&client,StatusChanged,FreeNoop,NULL);
    StartPump();
    status=@"Initialized (not authenticated)"; operation=@"SDK initialization completed";
}
static void TokenApplied(Discord_ClientResult *r,void *ctx) {
    bool ok=ResultOK(r,@"Token update",IsCurrent(ctx));
    if (!IsCurrent(ctx)) return;
    tokenBusy=false;
    if (!ok) { SetConsent(NO); operation=@"SDK rejected token; reconnect manually"; liveEnabled=NO; liveStatus=@"Needs login"; sessionActive=NO; attempted=false; ready=false; api.Discord_Client_Disconnect(&client); return; }
    if (WantsLive() && !liveEnabled) StartLive();
    if (!ready) { operation=@"Connecting to Discord"; api.Discord_Client_Connect(&client); }
    else operation=@"Discord login refreshed";
}
static void TokenReceived(Discord_ClientResult *r,Discord_String access,Discord_String refresh,Discord_AuthorizationTokenType type,int32_t expires,Discord_String scopes,void *ctx) {
    int http=r?(int)api.Discord_ClientResult_Status(r):0;
    bool ok=ResultOK(r,@"Token exchange / refresh",IsCurrent(ctx));
    if (IsCurrent(ctx)) {
        NSString *a=TokenString(access), *f=TokenString(refresh) ?: session[@"refresh"];
        if (!ok || type!=Discord_AuthorizationTokenType_Bearer || !a.length || expires<=0) {
            if (!ok && ValidSession(session) && (http==0 || http==429 || http>=500)) {
                tokenBusy=false; nextRefresh=NSProcessInfo.processInfo.systemUptime+120;
                if (!ready) retryConnection=nextRefresh;
                operation=@"Refresh interrupted · retry in two minutes";
                ReleaseString(access); ReleaseString(refresh); ReleaseString(scopes); return;
            }
            SetConsent(NO); tokenBusy=false; operation=@"OAuth exchange / refresh failed; connect again";
            liveEnabled=NO; liveStatus=@"Needs login"; sessionActive=NO; attempted=false;
            ready=false; api.Discord_Client_Disconnect(&client);
        } else {
            session=@{@"access":a,@"refresh":f?:@"",@"expires":@(NSDate.date.timeIntervalSince1970+expires)};
            SaveSession();
            operation=@"Applying OAuth token";
            api.Discord_Client_UpdateToken(&client,type,access,TokenApplied,FreeNoop,ctx);
        }
    }
    ReleaseString(access); ReleaseString(refresh); ReleaseString(scopes);
}
static void RefreshSession(void) {
    if (tokenBusy || !ValidSession(session)) return;
    tokenBusy=true; nextRefresh=NSProcessInfo.processInfo.systemUptime+60;
    operation=@"Refreshing remembered Discord login";
    api.Discord_Client_RefreshToken(&client,initializedID,Borrow([session[@"refresh"] UTF8String]),TokenReceived,FreeNoop,Context());
}
void MMPDirectAutoStart(void) {
    if (!WantsLive() || !MMPDirectValidID(AppID())) return;
    double now=NSProcessInfo.processInfo.systemUptime;
    if (sessionActive) {
        if (retryConnection && now>=retryConnection && !tokenBusy && ValidSession(session)) {
            retryConnection=0;
            if ([session[@"expires"] doubleValue]<=NSDate.date.timeIntervalSince1970+300) RefreshSession();
            else api.Discord_Client_Connect(&client);
            return;
        }
        if (ready && !tokenBusy && !publishing && ValidSession(session) && now>=nextRefresh &&
            [session[@"expires"] doubleValue]<=NSDate.date.timeIntervalSince1970+300) RefreshSession();
        return;
    }
    if (restored || authPending || tokenBusy || now<nextRestore) return;
    nextRestore=now+15;
    session=ReadSession();
    if (!session) { liveStatus=@"Needs saved login"; return; }
    MMPDirectInitialize();
    uint64_t idValue=0;
    if (!initialized || !MMPParseAppID(AppID().UTF8String,&idValue) || idValue!=initializedID) return;
    restored=true; attempted=true; sessionActive=YES; ++generation;
    if ([session[@"expires"] doubleValue]<=NSDate.date.timeIntervalSince1970+300) RefreshSession();
    else {
        tokenBusy=true; operation=@"Restoring remembered Discord login";
        api.Discord_Client_UpdateToken(&client,Discord_AuthorizationTokenType_Bearer,Borrow([session[@"access"] UTF8String]),TokenApplied,FreeNoop,Context());
    }
}
static void AuthorizationReceived(Discord_ClientResult *r,Discord_String code,Discord_String redirect,void *ctx) {
    bool ok=ResultOK(r,@"Authorize",IsCurrent(ctx));
    if (IsCurrent(ctx)) {
        authPending=false;
        authTiming=[NSString stringWithFormat:@"Callback after %.1f s; background pumps during attempt: %lu; code present: %@; redirect present: %@",
            NSProcessInfo.processInfo.systemUptime-authStartedAt,(unsigned long)(backgroundPumps-authStartBackgroundPumps),
            code.ptr && code.size ? @"Yes" : @"No",redirect.ptr && redirect.size ? @"Yes" : @"No"];
        if (!ok || !code.ptr || !code.size || !redirect.ptr || !redirect.size || !verifierValid) {
            // No token exchange was started. Let the user retry with a new PKCE verifier
            // after dismissing any host app sign-in workaround; no automatic retry.
            operation=@"Authorization failed or cancelled; you may retry"; sessionActive=NO;
            attempted=false; SetConsent(NO);
        } else {
            Discord_String secret={};
            api.Discord_AuthorizationCodeVerifier_Verifier(&verifier,&secret);
            operation=@"Authorization callback received; exchanging code";
            tokenBusy=true;
            api.Discord_Client_GetToken(&client,initializedID,code,secret,redirect,TokenReceived,FreeNoop,ctx);
            ReleaseString(secret);
        }
        DropVerifier();
    }
    ReleaseString(code); ReleaseString(redirect);
}
void MMPDirectAuthorize(void) {
    if (!initialized) MMPDirectInitialize();
    if (!initialized) return;
    if (authPending || sessionActive || publishing) { operation=@"Authorization or connection already active"; return; }
    if (attempted) { operation=@"A token exchange or connection was attempted; relaunch to retry"; return; }
    uint64_t appID=0;
    if (!MMPDirectValidID(AppID()) || !MMPParseAppID(AppID().UTF8String,&appID) || appID!=initializedID) { operation=@"Application ID changed; relaunch"; return; }
    retryConnection=0; session=nil; restored=true; attempted=true; authPending=true; sessionActive=YES; ++generation; ++authAttempts;
    SetConsent(YES);
    authStartedAt=NSProcessInfo.processInfo.systemUptime;
    authStartBackgroundPumps=backgroundPumps;
    authTiming=@"Awaiting SDK authorization callback";
    lastResult=@"Authorization started";
    Discord_AuthorizationArgs args={}; Discord_AuthorizationCodeChallenge challenge={}; Discord_String scopes={};
    api.Discord_Client_CreateAuthorizationCodeVerifier(&client,&verifier);
    verifierValid=verifier.opaque!=NULL;
    if (!verifierValid) { authPending=false; sessionActive=NO; attempted=false; SetConsent(NO); operation=@"SDK PKCE verifier creation failed"; return; }
    api.Discord_AuthorizationCodeVerifier_Challenge(&verifier,&challenge);
    api.Discord_Client_GetDefaultPresenceScopes(&scopes);
    api.Discord_AuthorizationArgs_Init(&args);
    api.Discord_AuthorizationArgs_SetClientId(&args,appID);
    api.Discord_AuthorizationArgs_SetScopes(&args,scopes);
    api.Discord_AuthorizationArgs_SetCodeChallenge(&args,&challenge);
    operation=@"Waiting for Discord authorization callback";
    api.Discord_Client_Authorize(&client,&args,AuthorizationReceived,FreeNoop,Context());
    api.Discord_AuthorizationArgs_Drop(&args);
    api.Discord_AuthorizationCodeChallenge_Drop(&challenge);
    ReleaseString(scopes);
}
static Discord_String Borrow(const char *v) { return {(uint8_t *)v,strlen(v)}; }
// Limit fields to 128 UTF-8 bytes without splitting Unicode graphemes.
static NSString *Field(NSString *input) {
    if (![input isKindOfClass:NSString.class]) return @"";
    NSMutableString *out=[NSMutableString new];
    __block NSUInteger n=0;
    [input enumerateSubstringsInRange:NSMakeRange(0,input.length) options:NSStringEnumerationByComposedCharacterSequences
        usingBlock:^(NSString *part,NSRange a,NSRange b,BOOL *stop) {
            (void)a; (void)b;
            NSUInteger bytes=[part lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
            if (bytes>128-n) { *stop=YES; return; }
            [out appendString:part]; n+=bytes;
        }];
    return out;
}
static void ClearActivity(void) {
    if (!ready || publishing) { clearOnReady=activityMayExist; return; }
    if (activityMayExist) api.Discord_Client_ClearRichPresence(&client);
    activityMayExist=false; clearOnReady=false; lastSignature=nil; lastTimes={};
}
static void Published(Discord_ClientResult *r,void *ctx) {
    bool current=IsCurrent(ctx);
    bool wasLive=liveRequest;
    bool ok=ResultOK(r,wasLive?@"Publish live":@"Publish test",current);
    if (!current) return;
    publishing=false; liveRequest=false;
    if (wasLive) {
        failedLive=!ok;
        if (ok) { liveAcknowledged++; if (liveEnabled) liveStatus=@"Enabled · last update acknowledged"; }
        else { liveFailures++; lastSignature=nil; if (liveEnabled) liveStatus=@"Enabled · retry after backoff"; }
        operation=ok ? @"Live music update acknowledged" : @"Live music update rejected";
    } else operation=ok ? @"Test update acknowledged; verify profile" : @"Test update rejected";
    if (clearAfterPublish || clearOnReady) { clearAfterPublish=false; ClearActivity(); operation=@"Clear requested (verify profile)"; }
    if (disconnectAfterPublish) { disconnectAfterPublish=false; MMPDirectDisconnect(); }
}
void MMPDirectPublishTest(void) {
    if (liveEnabled) { operation=@"Stop live music sharing before test"; return; }
    if (!ready || !sessionActive || publishing || tokenBusy) { operation=@"Not ready or update pending"; return; }
    Discord_Activity a={};
    api.Discord_Activity_Init(&a);
    api.Discord_Activity_SetType(&a,Discord_ActivityTypes_Listening);
    Discord_String title=Borrow("Music Presence test"),detail=Borrow("iOS SDK compatibility");
    api.Discord_Activity_SetDetails(&a,&title);
    api.Discord_Activity_SetState(&a,&detail);
    publishing=true; liveRequest=false; activityMayExist=true; operation=@"Publishing fixed test activity";
    api.Discord_Client_UpdateRichPresence(&client,&a,Published,FreeNoop,Context());
    api.Discord_Activity_Drop(&a);
}
void MMPDirectEnableLive(void) {
    SetConsent(YES);
    if (sessionActive && !ready && !authPending && !tokenBusy && session) { StartLive(); return; }
    if (ready && sessionActive) { if (disconnectAfterPublish) { SetConsent(NO); return; } if (!liveEnabled) StartLive(); return; }
    restored=false; nextRestore=0; MMPDirectAutoStart();
    if (!sessionActive) { SetConsent(NO); operation=@"Connect Discord if no remembered login is available"; }
}
static double NumberOrNaN(id value) { return [value isKindOfClass:NSNumber.class] ? [value doubleValue] : NAN; }
// Now Playing provides a local bitmap, not a public URL. A valid-looking
// external ID is only a candidate video ID. Check the public YouTube thumbnail
// before sending it to Discord; no local image is uploaded.
static NSString *artID, *artURL;
static double artRetry;
static BOOL smallArt, fallbackArt, triedCover;
static NSString *coverCandidate;
static NSCache<NSString *,NSDictionary *> *thumbnailCache;
NSString *MMPDirectArtworkSummary(void) {
    if (![NSUserDefaults.standardUserDefaults boolForKey:@"MMP5Artwork"]) return @"Artwork off";
    if (!liveEnabled || !ready) return @"Resolution affects data use. Discord controls display size.";
    return artStatus;
}
static NSURLSessionDataTask *artTask;
static NSUInteger artGeneration;
static NSString *ArtworkForTrack(id track, NSString *cover) {
    if (![track isKindOfClass:NSString.class] || [track length]!=11 ||
        [track rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-"] invertedSet]].location!=NSNotFound) {
        ++artGeneration; [artTask cancel]; artTask=nil; artID=nil; artURL=nil; artStatus=@"No valid candidate video ID"; return nil;
    }
    BOOL small=![NSUserDefaults.standardUserDefaults boolForKey:@"MMP5Artwork"] || [NSUserDefaults.standardUserDefaults boolForKey:@"MMP5Saver"];
    NSString *cacheKey=[NSString stringWithFormat:@"%d-%@-%@",(int)small,track,cover?:@""];
    if (!thumbnailCache) { thumbnailCache=[NSCache new]; thumbnailCache.countLimit=64; }
    if (![artID isEqualToString:track] || small!=smallArt || !((cover==coverCandidate) || [cover isEqual:coverCandidate])) {
        coverCandidate=[cover copy]; triedCover=NO;
        smallArt=small; fallbackArt=NO;
        ++artGeneration; [artTask cancel]; artTask=nil; artID=[track copy]; NSDictionary *cached=[thumbnailCache objectForKey:cacheKey];
        artURL=cached[@"url"]; artRetry=0;
        if (artURL) artStatus=[cached[@"info"] stringByAppendingString:@" · cached"];
    }
    if (artURL || artTask || NSProcessInfo.processInfo.systemUptime<artRetry) return artURL;
    artRetry=NSProcessInfo.processInfo.systemUptime+120;
    BOOL fallback=fallbackArt;
    BOOL square=coverCandidate.length && !triedCover;
    NSString *source=square ? @"Square cover" : [NSString stringWithUTF8String:MMPThumbnailName(smallArt,fallback)];
    NSString *candidate=square ? coverCandidate : [NSString stringWithFormat:@"https://i.ytimg.com/vi/%@/%@.jpg",artID,source];
    NSString *requestedID=artID; NSUInteger requestGeneration=++artGeneration;
    static NSURLSession *network;
    if (!network) {
        NSURLSessionConfiguration *c=NSURLSessionConfiguration.ephemeralSessionConfiguration;
        c.HTTPShouldSetCookies=NO; c.HTTPCookieStorage=nil; c.URLCredentialStorage=nil;
        c.timeoutIntervalForRequest=10; c.timeoutIntervalForResource=15;
        network=[NSURLSession sessionWithConfiguration:c];
    }
    artStatus=[NSString stringWithFormat:@"Checking %@…",source];
    artTask=[network dataTaskWithURL:[NSURL URLWithString:candidate] completionHandler:^(NSData *data,NSURLResponse *response,NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (requestGeneration!=artGeneration || ![artID isEqual:requestedID] || !liveEnabled) return;
            artTask=nil;
            NSHTTPURLResponse *http=[response isKindOfClass:NSHTTPURLResponse.class]?(NSHTTPURLResponse *)response:nil;
            UIImage *image=(!error && http.statusCode==200 && [response.URL.absoluteString isEqual:candidate] &&
                [response.MIMEType hasPrefix:@"image/"] && data.length<=1024*1024)?[UIImage imageWithData:data]:nil;
            if (image && MMPArtworkUsable(image.size.width,image.size.height,square)) {
                artURL=candidate;
                artStatus=[NSString stringWithFormat:@"%@ · %.0f × %.0f · %.1f KB%@",
                    source,image.size.width,image.size.height,(double)data.length/1000.0,
                    square?@"":@" · video fallback"];
                [thumbnailCache setObject:@{@"url":candidate,@"info":artStatus} forKey:cacheKey];
            } else if (square) {
                triedCover=YES; artRetry=0; artStatus=@"Square cover unavailable · checking video";
            } else if (!fallback) {
                fallbackArt=YES; artRetry=0; artStatus=@"Trying standard thumbnail";
            } else {
                fallbackArt=NO; artStatus=@"No usable public thumbnail";
            }
        });
    }];
    [artTask resume];
    return nil;
}
static void ResetArtwork(void) { ++artGeneration; [artTask cancel]; artTask=nil; artID=nil; artURL=nil; artStatus=@"No artwork requested"; }
void MMPDirectTick(NSDictionary *snapshot) {
    if (!ready || !sessionActive || publishing || tokenBusy) return;
    if (clearOnReady) ClearActivity();
    if (!liveEnabled) return;
    NSString *state=snapshot[@"state"], *title=Field(snapshot[@"title"]);
    bool playing=[state isEqual:@"playing"], paused=[state isEqual:@"paused"];
    if ((!playing&&!paused)||!title.length) {
        ResetArtwork();
        if (activityMayExist) { ClearActivity(); operation=@"Clear requested (no active playback)"; }
        liveStatus=@"Enabled · no shared playback"; return;
    }
    NSString *artist=Field(snapshot[@"artist"]), *album=Field(snapshot[@"album"]);
    NSString *description=artist.length?artist:@"Unknown artist";
    if (album.length) description=[NSString stringWithFormat:@"%@ · %@",description,album];
    if (paused) description=[@"Paused · " stringByAppendingString:description];
    description=Field(description);
    BOOL showArt=[NSUserDefaults.standardUserDefaults boolForKey:@"MMP5Artwork"];
    BOOL listen=[NSUserDefaults.standardUserDefaults boolForKey:@"MMP5Listen"];
    if (!showArt && !listen && artID) ResetArtwork();
    NSString *verified=(showArt || listen)?ArtworkForTrack(snapshot[@"track"],showArt?snapshot[@"cover"]:nil):nil;
    NSString *art=showArt?verified:nil;
    NSString *link=(listen && verified.length)?[@"https://music.youtube.com/watch?v=" stringByAppendingString:artID]:nil;
    NSString *signature=[NSString stringWithFormat:@"%@\n%@\n%@\n%@\n%@",state,title,description,snapshot[@"track"]?:@"",art?:@""];
    if (link) signature=[signature stringByAppendingFormat:@"\n%@",link];
    MMPPresenceTimes times={};
    if (playing) times=MMPPresenceTime(NSDate.date.timeIntervalSince1970,NumberOrNaN(snapshot[@"position"]),NumberOrNaN(snapshot[@"duration"]),NumberOrNaN(snapshot[@"rate"]));
    if ([lastSignature isEqualToString:signature] && !MMPPresenceTimeChanged(lastTimes,times)) return;
    double now=NSProcessInfo.processInfo.systemUptime;
    if (!MMPPresenceCanSend(now,lastLiveAttempt,failedLive)) return;
    Discord_Activity a={};
    api.Discord_Activity_Init(&a);
    api.Discord_Activity_SetType(&a,Discord_ActivityTypes_Listening);
    Discord_String detail=Borrow(title.UTF8String), line=Borrow(description.UTF8String);
    api.Discord_Activity_SetDetails(&a,&detail);
    api.Discord_Activity_SetState(&a,&line);
    if (art.length) {
        Discord_ActivityAssets assets={};
        api.Discord_ActivityAssets_Init(&assets);
        Discord_String url=Borrow(art.UTF8String);
        api.Discord_ActivityAssets_SetLargeImage(&assets,&url);
        api.Discord_Activity_SetAssets(&a,&assets);
        api.Discord_ActivityAssets_Drop(&assets);
    }
    if (link) {
        Discord_ActivityButton button={};
        api.Discord_ActivityButton_Init(&button);
        api.Discord_ActivityButton_SetLabel(&button,Borrow("Listen on YouTube Music"));
        api.Discord_ActivityButton_SetUrl(&button,Borrow(link.UTF8String));
        api.Discord_Activity_AddButton(&a,&button);
        api.Discord_ActivityButton_Drop(&button);
    }
    if (times.start_ms) {
        Discord_ActivityTimestamps t={};
        api.Discord_ActivityTimestamps_Init(&t);
        api.Discord_ActivityTimestamps_SetStart(&t,times.start_ms);
        api.Discord_ActivityTimestamps_SetEnd(&t,times.end_ms);
        api.Discord_Activity_SetTimestamps(&a,&t);
        api.Discord_ActivityTimestamps_Drop(&t);
    }
    lastSignature=signature; lastTimes=times; lastLiveAttempt=now;
    publishing=true; liveRequest=true; activityMayExist=true; operation=@"Publishing live music";
    api.Discord_Client_UpdateRichPresence(&client,&a,Published,FreeNoop,Context());
    api.Discord_Activity_Drop(&a);
}
void MMPDirectClear(void) {
    SetConsent(NO); liveEnabled=NO; liveStatus=@"Off"; ResetArtwork();
    if (publishing) { clearAfterPublish=true; operation=@"Clear queued after pending update"; return; }
    if (!ready) { clearOnReady=activityMayExist; operation=@"Not connected; clear queued if applicable"; return; }
    ClearActivity(); operation=@"Clear requested (verify profile)";
}
void MMPDirectDisconnect(void) {
    SetConsent(NO); liveEnabled=NO; liveStatus=@"Off"; ResetArtwork(); ForgetSession();
    if (!initialized) return;
    if (publishing) { disconnectAfterPublish=true; clearAfterPublish=true; operation=@"Disconnect queued after pending update"; return; }
    if (ready) ClearActivity();
    bool abort=authPending;
    retryConnection=0; ++generation; ready=false; authPending=false; tokenBusy=false; sessionActive=NO; attempted=false; restored=true;
    if (abort) api.Discord_Client_AbortAuthorize(&client);
    DropVerifier();
    api.Discord_Client_Disconnect(&client);
    operation=@"Disconnected; login forgotten";
}


