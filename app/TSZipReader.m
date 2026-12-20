#import "TSZipReader.h"
#import <fcntl.h>
#import <unistd.h>
#import <sys/stat.h>
#import <zlib.h>

@implementation TSZipEntry
@end

@interface TSZipReader () {
    int _fd;
    uint64_t _fileSize;
    NSMutableDictionary<NSString *, TSZipEntry *> *_map;
}
@property (nonatomic, copy, readwrite) NSArray<TSZipEntry *> *entries;
@end

static uint16_t TSLE16(const uint8_t *p) {
    return (uint16_t)(p[0] | (p[1] << 8));
}

static uint32_t TSLE32(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static NSData *TSReadAt(int fd, uint64_t offset, size_t length) {
    if (length == 0) {
        return [NSData data];
    }
    NSMutableData *d = [NSMutableData dataWithLength:length];
    uint8_t *buf = (uint8_t *)d.mutableBytes;
    size_t done = 0;
    while (done < length) {
        ssize_t n = pread(fd, buf + done, length - done, (off_t)(offset + done));
        if (n <= 0) {
            return nil;
        }
        done += (size_t)n;
    }
    return d;
}

@implementation TSZipReader

- (instancetype)initWithPath:(NSString *)path {
    self = [super init];
    if (!self) {
        return nil;
    }
    _fd = -1;
    _map = [NSMutableDictionary dictionary];
    if (path.length == 0) {
        return nil;
    }
    _fd = open(path.fileSystemRepresentation, O_RDONLY);
    if (_fd < 0) {
        return nil;
    }
    struct stat st;
    if (fstat(_fd, &st) != 0 || st.st_size < 22) {
        close(_fd);
        _fd = -1;
        return nil;
    }
    _fileSize = (uint64_t)st.st_size;

    size_t tailLen = (size_t)MIN(_fileSize, (uint64_t)66560);
    NSData *tail = TSReadAt(_fd, _fileSize - tailLen, tailLen);
    if (tail == nil) {
        close(_fd);
        _fd = -1;
        return nil;
    }
    const uint8_t *tp = (const uint8_t *)tail.bytes;
    NSInteger eocd = -1;
    for (NSInteger i = (NSInteger)tailLen - 22; i >= 0; i--) {
        if (TSLE32(tp + i) == 0x06054b50) {
            eocd = i;
            break;
        }
    }
    if (eocd < 0) {
        close(_fd);
        _fd = -1;
        return nil;
    }
    uint16_t total = TSLE16(tp + eocd + 10);
    uint32_t cdSize = TSLE32(tp + eocd + 12);
    uint32_t cdOffset = TSLE32(tp + eocd + 16);
    if (total == 0xFFFF || cdOffset == 0xFFFFFFFF || cdSize == 0xFFFFFFFF ||
        cdSize == 0 || (uint64_t)cdOffset + (uint64_t)cdSize > _fileSize) {
        close(_fd);
        _fd = -1;
        return nil;
    }

    NSData *cd = TSReadAt(_fd, cdOffset, cdSize);
    if (cd == nil) {
        close(_fd);
        _fd = -1;
        return nil;
    }
    NSMutableArray<TSZipEntry *> *arr = [NSMutableArray arrayWithCapacity:total];
    const uint8_t *p = (const uint8_t *)cd.bytes;
    size_t len = cd.length;
    size_t off = 0;
    for (uint32_t i = 0; i < total; i++) {
        if (off + 46 > len || TSLE32(p + off) != 0x02014b50) {
            break;
        }
        uint16_t flags = TSLE16(p + off + 8);
        uint16_t method = TSLE16(p + off + 10);
        uint32_t comp = TSLE32(p + off + 20);
        uint32_t uncomp = TSLE32(p + off + 24);
        uint16_t nameLen = TSLE16(p + off + 28);
        uint16_t extraLen = TSLE16(p + off + 30);
        uint16_t commentLen = TSLE16(p + off + 32);
        uint32_t lho = TSLE32(p + off + 42);
        if (off + 46 + (size_t)nameLen + extraLen + commentLen > len) {
            break;
        }
        NSString *name = [[NSString alloc] initWithBytes:p + off + 46
                                                  length:nameLen
                                                encoding:(flags & 0x800) ? NSUTF8StringEncoding : NSISOLatin1StringEncoding];
        if (name == nil) {
            name = [[NSString alloc] initWithBytes:p + off + 46 length:nameLen encoding:NSUTF8StringEncoding];
        }
        if (name.length > 0 && ![name hasSuffix:@"/"] && ![name containsString:@".."]) {
            TSZipEntry *e = [[TSZipEntry alloc] init];
            e.name = name;
            e.method = method;
            e.compressedSize = comp;
            e.uncompressedSize = uncomp;
            e.localHeaderOffset = lho;
            [arr addObject:e];
            _map[name] = e;
        }
        off += 46 + (size_t)nameLen + extraLen + commentLen;
    }
    if (arr.count == 0) {
        close(_fd);
        _fd = -1;
        return nil;
    }
    self.entries = arr;
    return self;
}

- (void)dealloc {
    if (_fd >= 0) {
        close(_fd);
        _fd = -1;
    }
}

- (TSZipEntry *)entryNamed:(NSString *)name {
    return name.length ? _map[name] : nil;
}

- (NSData *)dataForEntry:(TSZipEntry *)entry maxSize:(NSUInteger)maxSize {
    if (entry == nil || _fd < 0) {
        return nil;
    }
    NSData *lh = TSReadAt(_fd, entry.localHeaderOffset, 30);
    if (lh.length < 30 || TSLE32((const uint8_t *)lh.bytes) != 0x04034b50) {
        return nil;
    }
    const uint8_t *lp = (const uint8_t *)lh.bytes;
    uint16_t nameLen = TSLE16(lp + 26);
    uint16_t extraLen = TSLE16(lp + 28);
    uint64_t dataOffset = entry.localHeaderOffset + 30 + nameLen + extraLen;
    if (entry.compressedSize == 0) {
        return [NSData data];
    }
    if (entry.compressedSize > (uint64_t)64 * 1024 * 1024) {
        return nil;
    }
    if (dataOffset + entry.compressedSize > _fileSize) {
        return nil;
    }
    if (entry.method == 0) {
        if (entry.compressedSize > maxSize) {
            return nil;
        }
        return TSReadAt(_fd, dataOffset, (size_t)entry.compressedSize);
    }
    if (entry.method != 8) {
        return nil;
    }
    if (entry.uncompressedSize == 0 || entry.uncompressedSize > maxSize) {
        return nil;
    }
    NSData *comp = TSReadAt(_fd, dataOffset, (size_t)entry.compressedSize);
    if (comp == nil) {
        return nil;
    }
    NSMutableData *out = [NSMutableData dataWithLength:(NSUInteger)entry.uncompressedSize];
    if (out == nil) {
        return nil;
    }
    z_stream zs;
    memset(&zs, 0, sizeof(zs));
    zs.next_in = (Bytef *)comp.bytes;
    zs.avail_in = (uInt)comp.length;
    zs.next_out = (Bytef *)out.mutableBytes;
    zs.avail_out = (uInt)out.length;
    if (inflateInit2(&zs, -MAX_WBITS) != Z_OK) {
        return nil;
    }
    int rc = inflate(&zs, Z_FINISH);
    uLong produced = zs.total_out;
    inflateEnd(&zs);
    if (rc != Z_STREAM_END && rc != Z_OK && rc != Z_BUF_ERROR) {
        return nil;
    }
    if (produced == 0) {
        return nil;
    }
    out.length = (NSUInteger)produced;
    return out;
}

- (NSData *)prefixOfEntry:(TSZipEntry *)entry maxBytes:(NSUInteger)maxBytes {
    if (entry == nil || _fd < 0 || maxBytes == 0) {
        return nil;
    }
    NSData *lh = TSReadAt(_fd, entry.localHeaderOffset, 30);
    if (lh.length < 30 || TSLE32((const uint8_t *)lh.bytes) != 0x04034b50) {
        return nil;
    }
    const uint8_t *lp = (const uint8_t *)lh.bytes;
    uint16_t nameLen = TSLE16(lp + 26);
    uint16_t extraLen = TSLE16(lp + 28);
    uint64_t dataOffset = entry.localHeaderOffset + 30 + nameLen + extraLen;
    if (entry.compressedSize == 0) {
        return [NSData data];
    }
    if (dataOffset >= _fileSize) {
        return nil;
    }
    if (entry.method == 0) {
        uint64_t n = MIN((uint64_t)maxBytes, entry.compressedSize);
        if (dataOffset + n > _fileSize) {
            return nil;
        }
        return TSReadAt(_fd, dataOffset, (size_t)n);
    }
    if (entry.method != 8) {
        return nil;
    }
    uint64_t compRead = MIN(entry.compressedSize, (uint64_t)16 * 1024 * 1024);
    if (dataOffset + compRead > _fileSize) {
        compRead = _fileSize - dataOffset;
    }
    if (compRead == 0) {
        return nil;
    }
    NSData *comp = TSReadAt(_fd, dataOffset, (size_t)compRead);
    if (comp == nil) {
        return nil;
    }
    NSMutableData *out = [NSMutableData dataWithLength:maxBytes];
    if (out == nil) {
        return nil;
    }
    z_stream zs;
    memset(&zs, 0, sizeof(zs));
    zs.next_in = (Bytef *)comp.bytes;
    zs.avail_in = (uInt)comp.length;
    zs.next_out = (Bytef *)out.mutableBytes;
    zs.avail_out = (uInt)out.length;
    if (inflateInit2(&zs, -MAX_WBITS) != Z_OK) {
        return nil;
    }
    int rc = inflate(&zs, Z_SYNC_FLUSH);
    (void)rc;
    uLong produced = zs.total_out;
    inflateEnd(&zs);
    if (produced == 0) {
        return nil;
    }
    out.length = (NSUInteger)produced;
    return out;
}

@end
