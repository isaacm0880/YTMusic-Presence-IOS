#pragma once
#import <Foundation/Foundation.h>
#ifdef __cplusplus
extern "C" {
#endif
BOOL MMPDirectValidID(NSString *value);
NSString *MMPDirectReport(void);
BOOL MMPDirectSessionActive(void);
void MMPDirectInitialize(void);
void MMPDirectAutoStart(void);
void MMPDirectAuthorize(void);
void MMPDirectPublishTest(void);
BOOL MMPDirectRequested(void);
NSString *MMPDirectArtworkSummary(void);
NSString *MMPDirectSummary(void);
BOOL MMPDirectLiveEnabled(void);
void MMPDirectEnableLive(void);
void MMPDirectTick(NSDictionary *snapshot);
void MMPDirectClear(void);
void MMPDirectDisconnect(void);
#ifdef __cplusplus
}
#endif

