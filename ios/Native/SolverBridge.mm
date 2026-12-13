#import "SolverBridge.h"
#include <sstream>

@implementation SolverSearch {
    std::atomic_bool _cancelled;
}

- (instancetype)init {
    self = [super init];
    if (self) _cancelled.store(false, std::memory_order_relaxed);
    return self;
}

- (void)cancel {
    _cancelled.store(true, std::memory_order_relaxed);
}

- (BOOL)runWithGuessesPath:(nullable NSString *)path
                candidates:(NSArray<NSString *> *)candidates
                     turns:(NSInteger)turns
                    update:(void (^)(NSString *, NSInteger, NSInteger, NSInteger))update
                     error:(NSError **)error {
    try {
        if (turns < 1 || turns > 6) throw std::runtime_error("expected 1 to 6 turns");
        std::istringstream answers([candidates componentsJoinedByString:@"\n"].UTF8String);
        wordle::search(path.fileSystemRepresentation, answers, static_cast<int>(turns),
            [&](const std::string& guess, int solved, int64_t total, int worst) {
                update([NSString stringWithUTF8String:guess.c_str()], solved, total, worst);
            }, _cancelled);
        return YES;
    } catch (const std::exception& exception) {
        if (error) {
            NSString *message = [NSString stringWithUTF8String:exception.what()];
            if (!message) message = @"Could not read the dictionary.";
            *error = [NSError errorWithDomain:@"WordleSearch" code:1
                                     userInfo:@{NSLocalizedDescriptionKey: message}];
        }
        return NO;
    }
}
@end
