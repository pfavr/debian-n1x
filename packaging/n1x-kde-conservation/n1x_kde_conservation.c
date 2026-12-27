// SPDX-License-Identifier: MIT
/*
 * KDE PowerDevil KAuth helper shim for Arm64 Lenovo IDEA4003 laptops.
 *
 * KDE Plasma 6's chargethresholdhelper hardcodes the x86 Lenovo ACPI VPC path:
 *   /sys/bus/platform/drivers/ideapad_acpi/VPC2004:00/conservation_mode
 * whereas Arm64 Lenovo Yoga laptops (e.g. Yoga Pro 9 15N1X11 / 83SR) expose
 * the same ideapad_acpi attribute under ACPI HID IDEA4003:
 *   /sys/bus/platform/drivers/ideapad_acpi/IDEA4003:00/conservation_mode
 *
 * Loaded only into /usr/lib/kf6/kauth/libexec/chargethresholdhelper via D-Bus
 * activation wrapper when IDEA4003:00/conservation_mode is present.
 */

#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <stdarg.h>
#include <string.h>
#include <unistd.h>

#define VPC2004_CONSERVATION_PATH \
	"/sys/bus/platform/drivers/ideapad_acpi/VPC2004:00/conservation_mode"
#define IDEA4003_CONSERVATION_PATH \
	"/sys/bus/platform/drivers/ideapad_acpi/IDEA4003:00/conservation_mode"

struct stat;
struct stat64;
struct statx;

static const char *remap_path(const char *path)
{
	static int (*real_access)(const char *, int);

	if (!path || strcmp(path, VPC2004_CONSERVATION_PATH) != 0)
		return path;

	if (!real_access)
		real_access = dlsym(RTLD_NEXT, "access");

	if (real_access &&
	    real_access(VPC2004_CONSERVATION_PATH, F_OK) != 0 &&
	    real_access(IDEA4003_CONSERVATION_PATH, F_OK) == 0)
		return IDEA4003_CONSERVATION_PATH;

	return path;
}

int access(const char *pathname, int mode)
{
	static int (*real_fn)(const char *, int);

	if (!real_fn)
		real_fn = dlsym(RTLD_NEXT, "access");
	return real_fn(remap_path(pathname), mode);
}

int faccessat(int dirfd, const char *pathname, int mode, int flags)
{
	static int (*real_fn)(int, const char *, int, int);

	if (!real_fn)
		real_fn = dlsym(RTLD_NEXT, "faccessat");
	return real_fn(dirfd, remap_path(pathname), mode, flags);
}

int open(const char *pathname, int flags, ...)
{
	static int (*real_fn)(const char *, int, ...);
	mode_t mode = 0;

	if (!real_fn)
		real_fn = dlsym(RTLD_NEXT, "open");
	if (flags & (O_CREAT | O_TMPFILE)) {
		va_list ap;

		va_start(ap, flags);
		mode = va_arg(ap, mode_t);
		va_end(ap);
		return real_fn(remap_path(pathname), flags, mode);
	}
	return real_fn(remap_path(pathname), flags);
}

int open64(const char *pathname, int flags, ...)
{
	static int (*real_fn)(const char *, int, ...);
	mode_t mode = 0;

	if (!real_fn)
		real_fn = dlsym(RTLD_NEXT, "open64");
	if (flags & (O_CREAT | O_TMPFILE)) {
		va_list ap;

		va_start(ap, flags);
		mode = va_arg(ap, mode_t);
		va_end(ap);
		return real_fn(remap_path(pathname), flags, mode);
	}
	return real_fn(remap_path(pathname), flags);
}

int openat(int dirfd, const char *pathname, int flags, ...)
{
	static int (*real_fn)(int, const char *, int, ...);
	mode_t mode = 0;

	if (!real_fn)
		real_fn = dlsym(RTLD_NEXT, "openat");
	if (flags & (O_CREAT | O_TMPFILE)) {
		va_list ap;

		va_start(ap, flags);
		mode = va_arg(ap, mode_t);
		va_end(ap);
		return real_fn(dirfd, remap_path(pathname), flags, mode);
	}
	return real_fn(dirfd, remap_path(pathname), flags);
}

int openat64(int dirfd, const char *pathname, int flags, ...)
{
	static int (*real_fn)(int, const char *, int, ...);
	mode_t mode = 0;

	if (!real_fn)
		real_fn = dlsym(RTLD_NEXT, "openat64");
	if (flags & (O_CREAT | O_TMPFILE)) {
		va_list ap;

		va_start(ap, flags);
		mode = va_arg(ap, mode_t);
		va_end(ap);
		return real_fn(dirfd, remap_path(pathname), flags, mode);
	}
	return real_fn(dirfd, remap_path(pathname), flags);
}

int stat(const char *pathname, struct stat *statbuf)
{
	static int (*real_fn)(const char *, struct stat *);

	if (!real_fn)
		real_fn = dlsym(RTLD_NEXT, "stat");
	return real_fn(remap_path(pathname), statbuf);
}

int stat64(const char *pathname, struct stat64 *statbuf)
{
	static int (*real_fn)(const char *, struct stat64 *);

	if (!real_fn)
		real_fn = dlsym(RTLD_NEXT, "stat64");
	return real_fn(remap_path(pathname), statbuf);
}

int statx(int dirfd, const char *pathname, int flags,
	  unsigned int mask, struct statx *statxbuf)
{
	static int (*real_fn)(int, const char *, int, unsigned int,
			      struct statx *);

	if (!real_fn)
		real_fn = dlsym(RTLD_NEXT, "statx");
	return real_fn(dirfd, remap_path(pathname), flags, mask, statxbuf);
}
