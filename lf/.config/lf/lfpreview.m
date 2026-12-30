// lf's previewer, made to be fast: one small native program, no helper tools
// for the common kinds of file. ./preview builds it and runs it.
//
//   lfpreview FILE WIDTH HEIGHT X Y [preview|preload]
//
// Images, videos, PDFs and whatever QuickLook knows: a thumbnail kept in
// ~/.cache/lf/thumbs as compressed pixels. kitty is only told the path and
// reads the file itself. lf's preload makes the thumbnails before they are
// needed. Exit 1 tells lf not to remember the (empty) text output.
// Text goes to bat. Everything best shown as a listing (archives, databases,
// audio, programs, unknown files) goes to preview-more.

#import <AVFoundation/AVFoundation.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <QuickLookThumbnailing/QuickLookThumbnailing.h>
#include <dirent.h>
#include <fcntl.h>
#include <spawn.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <zlib.h>

#define CACHE_LIMIT (150LL << 20)     // bytes of thumbnails to keep
#define DISK_RESERVE (300LL << 20)    // never cache when the disk has less free
#define TRAILER 16

extern char **environ;

static const char *IMAGES = " png jpg jpeg jpe gif webp avif heic heif ico tif tiff bmp psd icns cr2 cr3 nef arw dng raw jp2 tga exr hdr ";
static const char *VIDEOS = " mov mp4 mkv webm avi mpg mpeg wmv flv m4v ogv 3gp vob ";
static const char *QUICKLOOK = " svg doc docx odt pages ppt pptx odp key xls xlsx ods numbers rtf ttf otf ttc woff woff2 epub usdz stl obj ";
static const char *LISTINGS = " plist db sqlite sqlite3 csv tsv ipynb html htm torrent"
	" zip jar war apk ipa aab whl xpi crx vsix cbz cbr tar gz tgz bz2 tbz tbz2 xz txz zst tzst lz4 lzma z 7z rar"
	" iso dmg pkg xar deb rpm cpio ar a gem mp3 m4a wav flac ogg opus aac aiff aif wma m4b mid midi"
	" pem crt cer der p12 pfx gpg pgp sig o so dylib pyc class wasm exe dll mo parquet ds_store ";

typedef struct { unsigned char *px; uint32_t w, h, ch; } Pixels; // ch: 3 RGB, 4 RGBA

static int in(const char *list, const char *ext) {
	char word[24];
	return *ext && snprintf(word, sizeof word, " %s ", ext) < (int)sizeof word && strstr(list, word);
}

// ---- making a thumbnail ----

static Pixels pixels(CGImageRef img, uint32_t max) {
	Pixels p = {0};
	if (!img) return p;
	double w = CGImageGetWidth(img), h = CGImageGetHeight(img);
	if (w < 1 || h < 1) return p;
	double k = MIN(1, max / MAX(w, h));
	p.w = MAX(1, lround(w * k)), p.h = MAX(1, lround(h * k));
	CGImageAlphaInfo a = CGImageGetAlphaInfo(img);
	BOOL alpha = !(a == kCGImageAlphaNone || a == kCGImageAlphaNoneSkipFirst || a == kCGImageAlphaNoneSkipLast);
	size_t n = (size_t)p.w * p.h;
	unsigned char *b = calloc(n, 4);
	CGColorSpaceRef rgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
	CGContextRef c = CGBitmapContextCreate(b, p.w, p.h, 8, p.w * 4, rgb,
		(CGBitmapInfo)(alpha ? kCGImageAlphaPremultipliedLast : kCGImageAlphaNoneSkipLast));
	CGColorSpaceRelease(rgb);
	if (!c) { free(b); return (Pixels){0}; }
	CGContextSetInterpolationQuality(c, kCGInterpolationMedium);
	CGContextDrawImage(c, CGRectMake(0, 0, p.w, p.h), img);
	CGContextRelease(c);
	if (alpha) {
		alpha = NO;
		for (size_t i = 0; i < n && !alpha; i++) alpha = b[i * 4 + 3] != 255;
	}
	if (alpha) { // kitty wants plain, not premultiplied, colour
		for (unsigned char *q = b, *e = b + n * 4; q < e; q += 4)
			if (q[3] && q[3] != 255)
				for (int j = 0; j < 3; j++) q[j] = MIN(255, (q[j] * 255 + q[3] / 2) / q[3]);
	} else {
		for (size_t i = 1; i < n; i++) memmove(b + i * 3, b + i * 4, 3);
	}
	p.ch = alpha ? 4 : 3;
	p.px = b;
	return p;
}

static CGImageRef fromImage(NSURL *url, uint32_t max) {
	CGImageSourceRef s = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
	if (!s) return NULL;
	CGImageRef img = CGImageSourceCreateThumbnailAtIndex(s, 0, (__bridge CFDictionaryRef)@{
		(id)kCGImageSourceCreateThumbnailFromImageAlways : @YES,
		(id)kCGImageSourceCreateThumbnailWithTransform : @YES, // the photo's rotation
		(id)kCGImageSourceThumbnailMaxPixelSize : @(max),
	});
	CFRelease(s);
	return img;
}

static CGImageRef fromVideo(NSURL *url, uint32_t max) {
	AVAssetImageGenerator *g = [AVAssetImageGenerator assetImageGeneratorWithAsset:[AVURLAsset assetWithURL:url]];
	g.appliesPreferredTrackTransform = YES;
	g.maximumSize = CGSizeMake(max, max);
	// any nearby key frame will do: exact frames are slow
	g.requestedTimeToleranceBefore = g.requestedTimeToleranceAfter = kCMTimePositiveInfinity;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
	CGImageRef img = [g copyCGImageAtTime:CMTimeMake(1, 1) actualTime:NULL error:NULL];
#pragma clang diagnostic pop
	if (img) return img;
	// webm, mkv and friends, which macOS cannot read
	char out[] = "/tmp/lfpreview-XXXXXX.jpg";
	int fd = mkstemps(out, 4);
	if (fd < 0) return NULL;
	close(fd);
	char size[16];
	snprintf(size, sizeof size, "%u", max);
	char *argv[] = {"ffmpegthumbnailer", "-i", (char *)url.fileSystemRepresentation, "-o", out, "-s", size, NULL};
	posix_spawn_file_actions_t fa;
	posix_spawn_file_actions_init(&fa);
	posix_spawn_file_actions_addopen(&fa, 1, "/dev/null", O_WRONLY, 0);
	posix_spawn_file_actions_addopen(&fa, 2, "/dev/null", O_WRONLY, 0);
	pid_t pid;
	int st;
	if (!posix_spawnp(&pid, argv[0], &fa, NULL, argv, environ)) {
		waitpid(pid, &st, 0);
		img = fromImage([NSURL fileURLWithPath:@(out)], max);
	}
	unlink(out);
	return img;
}

static CGImageRef fromPDF(NSURL *url, uint32_t max) {
	CGPDFDocumentRef d = CGPDFDocumentCreateWithURL((__bridge CFURLRef)url);
	CGPDFPageRef page = d ? CGPDFDocumentGetPage(d, 1) : NULL;
	CGImageRef img = NULL;
	if (page) {
		CGRect box = CGPDFPageGetBoxRect(page, kCGPDFCropBox);
		if (CGPDFPageGetRotationAngle(page) % 180) box.size = CGSizeMake(box.size.height, box.size.width);
		double k = max / MAX(1, MAX(box.size.width, box.size.height));
		size_t w = MAX(1, box.size.width * k), h = MAX(1, box.size.height * k);
		CGColorSpaceRef rgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
		CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, 0, rgb, (CGBitmapInfo)kCGImageAlphaNoneSkipLast);
		CGColorSpaceRelease(rgb);
		if (c) {
			CGContextSetRGBFillColor(c, 1, 1, 1, 1);
			CGContextFillRect(c, CGRectMake(0, 0, w, h));
			// CGPDFPageGetDrawingTransform never enlarges, so scale first
			CGContextScaleCTM(c, k, k);
			CGContextConcatCTM(c, CGPDFPageGetDrawingTransform(page, kCGPDFCropBox,
				CGRectMake(0, 0, box.size.width, box.size.height), 0, true));
			CGContextDrawPDFPage(c, page);
			img = CGBitmapContextCreateImage(c);
			CGContextRelease(c);
		}
	}
	if (d) CGPDFDocumentRelease(d);
	return img;
}

static CGImageRef fromQuickLook(NSURL *url, uint32_t max) {
	__block CGImageRef img = NULL;
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	QLThumbnailGenerationRequest *r = [[QLThumbnailGenerationRequest alloc] initWithFileAtURL:url
		size:CGSizeMake(max, max) scale:1
		representationTypes:QLThumbnailGenerationRequestRepresentationTypeThumbnail];
	[QLThumbnailGenerator.sharedGenerator generateBestRepresentationForRequest:r
		completionHandler:^(QLThumbnailRepresentation *t, NSError *e) {
			if (t.CGImage) img = CGImageRetain(t.CGImage);
			dispatch_semaphore_signal(done);
		}];
	dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC));
	return img;
}

// ---- the cache: zlib pixels, then 16 bytes (width, height, channels, compressed size) ----
// The pixels come first because kitty maps the file, and can only do that from a
// whole memory page: with the 16 bytes in front it refuses the file.

static char cacheDir[PATH_MAX], cachePath[PATH_MAX];

static void cacheName(const char *file, const struct stat *st, uint32_t max) {
	char key[PATH_MAX + 128];
	int n = snprintf(key, sizeof key, "%s|%lld|%ld.%ld|%u", file, (long long)st->st_size,
		st->st_mtimespec.tv_sec, st->st_mtimespec.tv_nsec, max);
	uint64_t h = 14695981039346656037ULL;
	for (int i = 0; i < n && i < (int)sizeof key; i++) h = (h ^ (unsigned char)key[i]) * 1099511628211ULL;
	snprintf(cacheDir, sizeof cacheDir, "%s/.cache/lf/thumbs", getenv("HOME") ?: "/tmp");
	snprintf(cachePath, sizeof cachePath, "%s/%016llx", cacheDir, h);
}

typedef struct { time_t t; off_t size; char name[24]; } Entry;
static int older(const void *a, const void *b) {
	time_t x = ((Entry *)a)->t, y = ((Entry *)b)->t;
	return (x > y) - (x < y);
}

static void prune(void) {
	DIR *d = opendir(cacheDir);
	if (!d) return;
	Entry *e = NULL;
	size_t n = 0, cap = 0;
	long long total = 0;
	for (struct dirent *f; (f = readdir(d));) {
		struct stat st;
		if (f->d_name[0] == '.' || strlen(f->d_name) >= 24 || fstatat(dirfd(d), f->d_name, &st, 0)) continue;
		if (n == cap) e = realloc(e, (cap = cap ? cap * 2 : 256) * sizeof *e);
		e[n].t = st.st_mtime, e[n].size = st.st_size;
		strcpy(e[n++].name, f->d_name);
		total += st.st_size;
	}
	if (total > CACHE_LIMIT) {
		qsort(e, n, sizeof *e, older);
		for (size_t i = 0; i < n && total > CACHE_LIMIT * 3 / 4; i++) {
			unlinkat(dirfd(d), e[i].name, 0);
			total -= e[i].size;
		}
	}
	closedir(d);
}

static void store(Pixels p) {
	struct statfs fs;
	char tmp[PATH_MAX + 16], parent[PATH_MAX];
	snprintf(parent, sizeof parent, "%s/..", cacheDir);
	if (mkdir(cacheDir, 0700) && errno == ENOENT) {
		[NSFileManager.defaultManager createDirectoryAtPath:@(cacheDir) withIntermediateDirectories:YES attributes:nil error:nil];
	}
	if (statfs(cacheDir, &fs) || (long long)fs.f_bavail * fs.f_bsize < DISK_RESERVE) return;
	uLong raw = (uLong)p.w * p.h * p.ch;
	uLongf len = compressBound(raw);
	unsigned char *z = malloc(len + TRAILER);
	if (compress2(z, &len, p.px, raw, 1) != Z_OK) { free(z); return; }
	uint32_t head[4] = {p.w, p.h, p.ch, (uint32_t)len};
	memcpy(z + len, head, TRAILER);
	snprintf(tmp, sizeof tmp, "%s.%d", cachePath, getpid());
	int fd = open(tmp, O_WRONLY | O_CREAT | O_TRUNC, 0600);
	if (fd >= 0) {
		BOOL ok = write(fd, z, len + TRAILER) == (ssize_t)(len + TRAILER);
		close(fd);
		if (!ok || rename(tmp, cachePath)) unlink(tmp); // whole files only
	}
	free(z);
	if (getpid() % 16 == 0) prune();
}

// ---- drawing with kitty's graphics protocol ----

// Marks for row 0, 1, 2... of a placeholder cell (kitty's rowcolumn-diacritics)
static const uint16_t ROWS[] = {0x305,0x30d,0x30e,0x310,0x312,0x33d,0x33e,0x33f,0x346,0x34a,0x34b,0x34c,0x350,0x351,0x352,0x357,0x35b,0x363,0x364,0x365,0x366,0x367,0x368,0x369,0x36a,0x36b,0x36c,0x36d,0x36e,0x36f,0x483,0x484,0x485,0x486,0x487,0x592,0x593,0x594,0x595,0x597,0x598,0x599,0x59c,0x59d,0x59e,0x59f,0x5a0,0x5a1,0x5a8,0x5a9,0x5ab,0x5ac,0x5af,0x5c4,0x610,0x611,0x612,0x613,0x614,0x615,0x616,0x617,0x657,0x658,0x659,0x65a,0x65b,0x65d,0x65e,0x6d6,0x6d7,0x6d8,0x6d9,0x6da,0x6db,0x6dc,0x6df,0x6e0,0x6e1,0x6e2,0x6e4,0x6e7,0x6e8,0x6eb,0x6ec,0x730,0x732,0x733,0x735,0x736,0x73a,0x73d,0x73f,0x740,0x741,0x743,0x745,0x747,0x749,0x74a};
#define NROWS (int)(sizeof ROWS / sizeof *ROWS)

static NSMutableData *out;
static void put(const char *f, ...) {
	char b[PATH_MAX * 2];
	va_list a;
	va_start(a, f);
	int n = vsnprintf(b, sizeof b, f, a);
	va_end(a);
	[out appendBytes:b length:MIN(n, (int)sizeof b - 1)];
}
static void putRune(uint32_t c) {
	unsigned char b[4];
	int n;
	if (c < 0x800) b[0] = 0xC0 | c >> 6, b[1] = 0x80 | (c & 63), n = 2;
	else if (c < 0x10000) b[0] = 0xE0 | c >> 12, b[1] = 0x80 | (c >> 6 & 63), b[2] = 0x80 | (c & 63), n = 3;
	else b[0] = 0xF0 | c >> 18, b[1] = 0x80 | (c >> 12 & 63), b[2] = 0x80 | (c >> 6 & 63), b[3] = 0x80 | (c & 63), n = 4;
	[out appendBytes:b length:n];
}
static BOOL tmux;
static void command(const char *keys, const char *payload) {
	if (tmux) put("\033Ptmux;\033\033_G%s;%s\033\033\\\033\\", keys, payload);
	else put("\033_G%s;%s\033\\", keys, payload);
}

static int tty = -1, cols, rows, x, y;
static double cellW = 10, cellH = 20;

// where: the data's source keys (t=...), path: the file or shared memory name
static void draw(uint32_t w, uint32_t h, uint32_t ch, const char *where, const char *path) {
	double k = MIN(1, MIN(cols * cellW / w, rows * cellH / h));
	int c = MIN(cols, MAX(1, (int)ceil(w * k / cellW - 0.01)));
	int r = MIN(MIN(rows, NROWS), MAX(1, (int)ceil(h * k / cellH - 0.01)));
	struct timespec now;
	clock_gettime(CLOCK_REALTIME, &now);
	// Each lf ($id is its process id) has 1024 picture ids of its own, which
	// ./cleaner deletes. A new id each time: inside tmux, cells left over from the
	// last picture then point at nothing instead of at a piece of this one.
	uint32_t first = (uint32_t)(atoi(getenv("id") ?: "0") % 16383 + 1) << 10;
	uint32_t id = first | (now.tv_nsec >> 16 & 1023);
	char old[64];
	snprintf(old, sizeof old, "a=d,d=R,q=2,x=%u,y=%u", first, first | 1023);
	NSString *b64 = [[NSData dataWithBytes:path length:strlen(path)] base64EncodedStringWithOptions:0];
	char keys[256], fit[48] = "";
	if (tmux) snprintf(fit, sizeof fit, ",U=1,c=%d,r=%d", c, r);
	else if (k < 1) { // one side only: kitty keeps the proportions
		if (cols * cellW / w < rows * cellH / h) snprintf(fit, sizeof fit, ",c=%d", cols);
		else snprintf(fit, sizeof fit, ",r=%d", rows);
	}
	snprintf(keys, sizeof keys, "a=T,q=2,C=1,i=%u,f=%u,s=%u,v=%u,%s%s", id, ch * 8, w, h, where, fit);
	out = [NSMutableData data];
	put("\0337\033[%d;%dH", y + 1, x + 1);
	command(old, "");
	command(keys, b64.UTF8String);
	if (tmux) { // tmux moves these cells around like text; kitty paints the image on them
		for (int i = 0; i < r; i++) {
			put("\033[%d;%dH\033[38;2;%u;%u;%um", y + 1 + i, x + 1, id >> 16, id >> 8 & 255, id & 255);
			for (int j = 0; j < c; j++) {
				putRune(0x10EEEE);
				if (j == 0) putRune(ROWS[i]), putRune(ROWS[0]);
			}
		}
		put("\033[39m");
	}
	put("\0338");
	const char *b = out.bytes; // in one go, so lf's own drawing cannot land inside
	for (size_t left = out.length; left;) {
		ssize_t n = write(tty, b, left);
		if (n < 0 && errno == EINTR) continue;
		if (n <= 0) break;
		b += n, left -= n;
	}
}

static BOOL drawCached(void) {
	int fd = open(cachePath, O_RDONLY);
	if (fd < 0) return NO;
	uint32_t head[4] = {0};
	off_t end = lseek(fd, -TRAILER, SEEK_END);
	BOOL ok = end > 0 && read(fd, head, TRAILER) == TRAILER && head[0] && head[1] && head[3] == end;
	if (ok) futimes(fd, NULL); // used now: pruned last
	close(fd);
	if (!ok) return NO;
	char where[64];
	snprintf(where, sizeof where, "t=f,o=z,S=%u", head[3]);
	draw(head[0], head[1], head[2], where, cachePath);
	return YES;
}

static BOOL drawNew(Pixels p) {
	char name[32], where[64];
	size_t len = (size_t)p.w * p.h * p.ch;
	snprintf(name, sizeof name, "/lfpreview-%d", getpid());
	int fd = shm_open(name, O_CREAT | O_EXCL | O_RDWR, 0600);
	if (fd < 0) return NO;
	void *m = ftruncate(fd, len) ? MAP_FAILED : mmap(NULL, len, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
	close(fd);
	if (m == MAP_FAILED) { shm_unlink(name); return NO; }
	memcpy(m, p.px, len);
	munmap(m, len);
	snprintf(where, sizeof where, "t=s,S=%zu", len);
	draw(p.w, p.h, p.ch, where, name); // kitty deletes the shared memory
	return YES;
}

// ---- text and the rest ----

static BOOL looksLikeText(const char *file) {
	unsigned char b[4096];
	int fd = open(file, O_RDONLY);
	if (fd < 0) return NO;
	ssize_t n = read(fd, b, sizeof b);
	close(fd);
	if (n < 0 || (n >= 5 && !memcmp(b, "%PDF-", 5))) return NO;
	int odd = 0;
	for (ssize_t i = 0; i < n; i++) {
		if (!b[i]) return NO;
		odd += b[i] < 32 && !strchr("\t\n\r\f\033\b", b[i]);
	}
	return odd * 20 <= n;
}

// Files whose name says nothing: programs and archives, by their first bytes
static BOOL isListing(const char *file) {
	unsigned char b[8] = {0};
	int fd = open(file, O_RDONLY);
	if (fd < 0) return NO;
	read(fd, b, sizeof b);
	close(fd);
	static const char *magic[] = {"\xCF\xFA\xED\xFE", "\xCA\xFE\xBA\xBE", "\x7F" "ELF", "PK\3\4", "Rar!", "7z\xBC\xAF", "\xFD" "7zX", "\x28\xB5\x2F\xFD", "SQLi"};
	for (size_t i = 0; i < sizeof magic / sizeof *magic; i++)
		if (!memcmp(b, magic[i], 4)) return YES;
	return b[0] == 0x1F && b[1] == 0x8B;
}

static void text(char *file, char *width, int height, off_t size) {
	char range[16], widthArg[40], nameArg[PATH_MAX + 16];
	snprintf(range, sizeof range, "-r:%d", height);
	snprintf(widthArg, sizeof widthArg, "--terminal-width=%s", width);
	snprintf(nameArg, sizeof nameArg, "--file-name=%s", file);
	if (size > 256 << 10) { // one endless line would keep bat busy: give it the start
		int p[2];
		if (!pipe(p) && !fork()) {
			char *b = malloc(64 << 10);
			int fd = open(file, O_RDONLY);
			ssize_t n = read(fd, b, 64 << 10);
			close(p[0]), close(1);
			if (n > 0) write(p[1], b, n);
			_exit(0);
		}
		dup2(p[0], 0), close(p[0]), close(p[1]);
		execlp("bat", "bat", "--color=always", "--style=plain", "--paging=never", "--wrap=character", widthArg, range, nameArg, "-", NULL);
	} else {
		execlp("bat", "bat", "--color=always", "--style=changes", "--paging=never", "--wrap=character", widthArg, range, "--", file, NULL);
	}
	execlp("head", "head", "-n", range + 2, file, NULL);
	_exit(1);
}

static void more(char **argv) {
	char script[PATH_MAX];
	snprintf(script, sizeof script, "%s/.config/lf/preview-more", getenv("HOME") ?: "");
	argv[0] = script;
	execv(script, argv);
	_exit(1);
}

int main(int argc, char **argv) {
	if (argc < 6) return fprintf(stderr, "usage: lfpreview FILE WIDTH HEIGHT X Y [preview|preload]\n"), 2;
	char *file = argv[1];
	cols = atoi(argv[2]), rows = atoi(argv[3]), x = atoi(argv[4]), y = atoi(argv[5]);
	BOOL preload = argc > 6 && !strcmp(argv[6], "preload");
	struct stat st;
	if (stat(file, &st) || cols < 1 || rows < 1) return 1;
	if (!S_ISREG(st.st_mode) || !st.st_size) return 0;

	char ext[16] = "";
	const char *base = strrchr(file, '/') ?: file, *dot = strrchr(base, '.');
	if (dot && strlen(dot + 1) < sizeof ext)
		for (int i = 0; dot[1 + i]; i++) ext[i] = tolower(dot[1 + i]);

	enum { IMAGE, VIDEO, PDF, QL } kind;
	if (in(IMAGES, ext)) kind = IMAGE;
	else if (in(VIDEOS, ext)) kind = VIDEO;
	else if (!strcmp(ext, "pdf")) kind = PDF;
	else if (in(QUICKLOOK, ext)) kind = QL;
	else if (in(LISTINGS, ext)) more(argv);
	else if (looksLikeText(file)) text(file, argv[2], rows, st.st_size);
	else if (isListing(file)) more(argv);
	else kind = QL;

	tty = open("/dev/tty", O_WRONLY);
	struct winsize ws;
	if (!ioctl(tty, TIOCGWINSZ, &ws) && ws.ws_xpixel && ws.ws_col)
		cellW = (double)ws.ws_xpixel / ws.ws_col, cellH = (double)ws.ws_ypixel / ws.ws_row;
	tmux = getenv("TMUX") != NULL;
	// a few fixed sizes, so resizing the window rarely needs new thumbnails
	uint32_t max = MIN(2048, ((uint32_t)MAX(cols * cellW, rows * cellH) + 511) / 512 * 512);

	cacheName(file, &st, max);
	if (preload ? !access(cachePath, R_OK) : drawCached()) return 1;

	@autoreleasepool {
		NSURL *url = [NSURL fileURLWithPath:@(file)];
		CGImageRef img = kind == VIDEO ? fromVideo(url, max) : kind == PDF ? fromPDF(url, max)
			: kind == IMAGE ? fromImage(url, max) : NULL;
		if (!img && kind == QL && !*ext) img = fromImage(url, max); // a picture without an extension
		if (!img) img = fromQuickLook(url, max);
		Pixels p = pixels(img, max);
		if (!p.px) more(argv);
		if (preload) {
			store(p);
		} else if (drawNew(p) && !fork()) {
			// save it after showing it, and let go of lf's pipe so it does not wait
			int null = open("/dev/null", O_RDWR);
			dup2(null, 0), dup2(null, 1), dup2(null, 2);
			setsid();
			store(p);
			_exit(0);
		}
	}
	return 1;
}
