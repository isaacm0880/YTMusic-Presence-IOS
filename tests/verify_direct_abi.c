// Run locally with -I/path/to/official/device/framework/Headers.
#define MMP_VERIFY_VENDOR_ABI 1
#include "../tweak/DirectABI.h"
#include <stddef.h>
#define CHECK(ret,name,args) _Static_assert(__builtin_types_compatible_p(__typeof__(&name),ret (*) args),"signature mismatch: " #name);
MMP_SDK_FUNCTIONS(CHECK)
#undef CHECK
#define HANDLE(n) _Static_assert(sizeof(n)==sizeof(void*) && offsetof(n,opaque)==0,"handle mismatch: " #n);
HANDLE(Discord_Client) HANDLE(Discord_ClientResult) HANDLE(Discord_Activity) HANDLE(Discord_ActivityTimestamps) HANDLE(Discord_ActivityAssets) HANDLE(Discord_ActivityButton)
HANDLE(Discord_AuthorizationArgs) HANDLE(Discord_AuthorizationCodeVerifier) HANDLE(Discord_AuthorizationCodeChallenge)
_Static_assert(sizeof(Discord_String)==2*sizeof(void*) && offsetof(Discord_String,size)==sizeof(void*),"string mismatch");
_Static_assert(sizeof(Discord_Client_Status)==4 && sizeof(Discord_Client_Error)==4 && sizeof(Discord_ActivityTypes)==4 && sizeof(Discord_AuthorizationTokenType)==4,"enum size");
_Static_assert(Discord_Client_Status_Disconnected==0 && Discord_Client_Status_Ready==3 && Discord_ActivityTypes_Listening==2 && Discord_AuthorizationTokenType_Bearer==1,"enum mismatch");
int main(void) { return 0; }

