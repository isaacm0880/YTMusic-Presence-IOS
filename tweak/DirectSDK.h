#pragma once
#import <Foundation/Foundation.h>
#ifdef __cplusplus
extern "C" {
#endif
BOOL MMPDirectValidID(NSString *value);
NSString *MMPDirectReport(void);
BOOL MMPDirectBlocksRelay(void);
void MMPDirectInitialize(void);
void MMPDirectAuthorize(void);
void MMPDirectPublishTest(void);
void MMPDirectClear(void);
void MMPDirectDisconnect(void);
#ifdef __cplusplus
}
#endif
