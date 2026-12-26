#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^OTPythonEventHandler)(NSDictionary<NSString *, id> *event);

/// Minimal thread-safe bridge hosting the embedded CPython 3.13 vault runtime.
@interface PythonBridge : NSObject

+ (instancetype)shared;

/// Starts CPython and invokes `vault.start(send)` on a dedicated serial queue.
/// Safe to call multiple times; subsequent calls update the event handler.
- (void)startWithHandler:(OTPythonEventHandler)handler;

/// Enqueues a JSON command dictionary for `vault.handle(payload)`.
- (void)sendCommand:(NSDictionary<NSString *, id> *)command;

@end

NS_ASSUME_NONNULL_END
