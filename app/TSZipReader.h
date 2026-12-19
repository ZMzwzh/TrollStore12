#import <Foundation/Foundation.h>

@interface TSZipEntry : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) uint16_t method;
@property (nonatomic, assign) uint64_t compressedSize;
@property (nonatomic, assign) uint64_t uncompressedSize;
@property (nonatomic, assign) uint64_t localHeaderOffset;
@end

// Minimal read-only ZIP reader (central directory + stored/deflate entries) used to peek at IPA metadata.
@interface TSZipReader : NSObject
@property (nonatomic, copy, readonly) NSArray<TSZipEntry *> *entries;
- (instancetype)initWithPath:(NSString *)path;
- (TSZipEntry *)entryNamed:(NSString *)name;
- (NSData *)dataForEntry:(TSZipEntry *)entry maxSize:(NSUInteger)maxSize;
@end
