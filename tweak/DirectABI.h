#pragma once
// Small ABI binding for the publicly documented SDK APIs used by this experiment.
// Verify against the user's official cdiscord.h with tests/verify_direct_abi.c.
// The SDK implementation and its vendor headers are not part of this repository.
#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>
#ifdef MMP_VERIFY_VENDOR_ABI
#include <cdiscord.h>
#else
#define MMP_OPAQUE(n) typedef struct n { void *opaque; } n
MMP_OPAQUE(Discord_Client);
MMP_OPAQUE(Discord_ClientResult);
MMP_OPAQUE(Discord_Activity);
MMP_OPAQUE(Discord_ActivityAssets);
MMP_OPAQUE(Discord_ActivityButton);
MMP_OPAQUE(Discord_ActivityTimestamps);
MMP_OPAQUE(Discord_AuthorizationArgs);
MMP_OPAQUE(Discord_AuthorizationCodeVerifier);
MMP_OPAQUE(Discord_AuthorizationCodeChallenge);
#undef MMP_OPAQUE
typedef struct { uint8_t *ptr; size_t size; } Discord_String;
typedef int32_t Discord_Client_Status;
typedef int32_t Discord_Client_Error;
typedef int32_t Discord_AuthorizationTokenType;
typedef int32_t Discord_ActivityTypes;
typedef int32_t Discord_ErrorType;
typedef int32_t Discord_HttpStatusCode;
typedef void (*Discord_FreeFn)(void *);
typedef void (*Discord_Client_OnStatusChanged)(Discord_Client_Status,Discord_Client_Error,int32_t,void *);
typedef void (*Discord_Client_AuthorizationCallback)(Discord_ClientResult *,Discord_String,Discord_String,void *);
typedef void (*Discord_Client_TokenExchangeCallback)(Discord_ClientResult *,Discord_String,Discord_String,Discord_AuthorizationTokenType,int32_t,Discord_String,void *);
typedef void (*Discord_Client_UpdateTokenCallback)(Discord_ClientResult *,void *);
typedef void (*Discord_Client_UpdateRichPresenceCallback)(Discord_ClientResult *,void *);
enum { Discord_Client_Status_Disconnected=0, Discord_Client_Status_Ready=3, Discord_ActivityTypes_Listening=2, Discord_AuthorizationTokenType_Bearer=1 };
#endif
// Function-pointer table, no hard linkage or embedded SDK.
#define MMP_SDK_FUNCTIONS(X) \
 X(int32_t,Discord_Client_GetVersionMajor,(void)) \
 X(int32_t,Discord_Client_GetVersionMinor,(void)) \
 X(int32_t,Discord_Client_GetVersionPatch,(void)) \
 X(void,Discord_Free,(void *)) \
 X(void,Discord_RunCallbacks,(void)) \
 X(void,Discord_Client_Init,(Discord_Client *)) \
 X(void,Discord_Client_SetApplicationId,(Discord_Client *,uint64_t)) \
 X(void,Discord_Client_SetStatusChangedCallback,(Discord_Client *,Discord_Client_OnStatusChanged,Discord_FreeFn,void *)) \
 X(void,Discord_Client_GetDefaultPresenceScopes,(Discord_String *)) \
 X(void,Discord_Client_CreateAuthorizationCodeVerifier,(Discord_Client *,Discord_AuthorizationCodeVerifier *)) \
 X(void,Discord_AuthorizationCodeVerifier_Challenge,(Discord_AuthorizationCodeVerifier *,Discord_AuthorizationCodeChallenge *)) \
 X(void,Discord_AuthorizationCodeVerifier_Verifier,(Discord_AuthorizationCodeVerifier *,Discord_String *)) \
 X(void,Discord_AuthorizationCodeVerifier_Drop,(Discord_AuthorizationCodeVerifier *)) \
 X(void,Discord_AuthorizationCodeChallenge_Drop,(Discord_AuthorizationCodeChallenge *)) \
 X(void,Discord_AuthorizationArgs_Init,(Discord_AuthorizationArgs *)) \
 X(void,Discord_AuthorizationArgs_SetClientId,(Discord_AuthorizationArgs *,uint64_t)) \
 X(void,Discord_AuthorizationArgs_SetScopes,(Discord_AuthorizationArgs *,Discord_String)) \
 X(void,Discord_AuthorizationArgs_SetCodeChallenge,(Discord_AuthorizationArgs *,Discord_AuthorizationCodeChallenge *)) \
 X(void,Discord_AuthorizationArgs_Drop,(Discord_AuthorizationArgs *)) \
 X(void,Discord_Client_Authorize,(Discord_Client *,Discord_AuthorizationArgs *,Discord_Client_AuthorizationCallback,Discord_FreeFn,void *)) \
 X(void,Discord_Client_AbortAuthorize,(Discord_Client *)) \
 X(void,Discord_Client_GetToken,(Discord_Client *,uint64_t,Discord_String,Discord_String,Discord_String,Discord_Client_TokenExchangeCallback,Discord_FreeFn,void *)) \
 X(void,Discord_Client_RefreshToken,(Discord_Client *,uint64_t,Discord_String,Discord_Client_TokenExchangeCallback,Discord_FreeFn,void *)) \
 X(void,Discord_Client_UpdateToken,(Discord_Client *,Discord_AuthorizationTokenType,Discord_String,Discord_Client_UpdateTokenCallback,Discord_FreeFn,void *)) \
 X(bool,Discord_ClientResult_Successful,(Discord_ClientResult *)) \
 X(Discord_ErrorType,Discord_ClientResult_Type,(Discord_ClientResult *)) \
 X(int32_t,Discord_ClientResult_ErrorCode,(Discord_ClientResult *)) \
 X(Discord_HttpStatusCode,Discord_ClientResult_Status,(Discord_ClientResult *)) \
 X(void,Discord_ClientResult_Error,(Discord_ClientResult *,Discord_String *)) \
 X(void,Discord_ClientResult_Drop,(Discord_ClientResult *)) \
 X(void,Discord_Client_Connect,(Discord_Client *)) \
 X(void,Discord_Client_Disconnect,(Discord_Client *)) \
 X(void,Discord_Activity_Init,(Discord_Activity *)) \
 X(void,Discord_Activity_SetType,(Discord_Activity *,Discord_ActivityTypes)) \
 X(void,Discord_Activity_SetDetails,(Discord_Activity *,Discord_String *)) \
 X(void,Discord_Activity_SetState,(Discord_Activity *,Discord_String *)) \
 X(void,Discord_ActivityTimestamps_Init,(Discord_ActivityTimestamps *)) \
 X(void,Discord_ActivityTimestamps_Drop,(Discord_ActivityTimestamps *)) \
 X(void,Discord_ActivityTimestamps_SetStart,(Discord_ActivityTimestamps *,uint64_t)) \
 X(void,Discord_ActivityTimestamps_SetEnd,(Discord_ActivityTimestamps *,uint64_t)) \
 X(void,Discord_Activity_SetTimestamps,(Discord_Activity *,Discord_ActivityTimestamps *)) \
 X(void,Discord_ActivityButton_Init,(Discord_ActivityButton *)) \
 X(void,Discord_ActivityButton_Drop,(Discord_ActivityButton *)) \
 X(void,Discord_ActivityButton_SetLabel,(Discord_ActivityButton *,Discord_String)) \
 X(void,Discord_ActivityButton_SetUrl,(Discord_ActivityButton *,Discord_String)) \
 X(void,Discord_Activity_AddButton,(Discord_Activity *,const Discord_ActivityButton *)) \
 X(void,Discord_ActivityAssets_Init,(Discord_ActivityAssets *)) \
 X(void,Discord_ActivityAssets_Drop,(Discord_ActivityAssets *)) \
 X(void,Discord_ActivityAssets_SetLargeImage,(Discord_ActivityAssets *,Discord_String *)) \
 X(void,Discord_ActivityAssets_SetLargeText,(Discord_ActivityAssets *,Discord_String *)) \
 X(void,Discord_Activity_SetAssets,(Discord_Activity *,Discord_ActivityAssets *)) \
 X(void,Discord_Activity_Drop,(Discord_Activity *)) \
 X(void,Discord_Client_UpdateRichPresence,(Discord_Client *,Discord_Activity *,Discord_Client_UpdateRichPresenceCallback,Discord_FreeFn,void *)) \
 X(void,Discord_Client_ClearRichPresence,(Discord_Client *))
typedef struct {
#define MMP_DECLARE(ret,name,args) ret (*name) args;
 MMP_SDK_FUNCTIONS(MMP_DECLARE)
#undef MMP_DECLARE
} MMPDiscordAPI;

