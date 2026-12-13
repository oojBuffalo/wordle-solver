#import <Foundation/Foundation.h>
#import "../../engine.h"

NS_ASSUME_NONNULL_BEGIN

NS_SWIFT_SENDABLE
@interface SolverSearch : NSObject
// Run synchronously on a worker. cancel may be called from any thread.
// With a nil path, all guesses must be possible answers at the time they are played.
- (BOOL)runWithGuessesPath:(nullable NSString *)path
                candidates:(NSArray<NSString *> *)candidates
                     turns:(NSInteger)turns
                    update:(void (^)(NSString *guess, NSInteger solved, NSInteger total, NSInteger worst))update
                     error:(NSError **)error NS_SWIFT_NAME(run(guessesPath:candidates:turns:update:));
- (void)cancel;
@end

NS_ASSUME_NONNULL_END
