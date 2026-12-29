// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^OTPythonEventHandler)(NSDictionary<NSString *, id> *event);

/// Minimal thread-safe bridge hosting the embedded CPython 3.13 vault runtime.
@interface PythonBridge : NSObject

+ (instancetype)shared;

/// Starts CPython and invokes `vault.start(send)` on a dedicated serial queue.
/// Optional `vaultPath` overrides the default app-container vault directory.
- (void)startWithVaultPath:(nullable NSString *)vaultPath handler:(OTPythonEventHandler)handler;

/// Backwards-compatible starter using the default container path.
- (void)startWithHandler:(OTPythonEventHandler)handler;

/// Switches the active Python vault to a new directory (e.g., shared Files folder).
- (void)switchVaultPath:(NSString *)vaultPath;

/// Enqueues a JSON command dictionary for `vault.handle(payload)`.
- (void)sendCommand:(NSDictionary<NSString *, id> *)command;

@end

NS_ASSUME_NONNULL_END
