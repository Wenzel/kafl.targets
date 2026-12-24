/*
 * Zephyr FS fuzzing sample: the payload is a FAT disk image
 *
 * Copyright 2019-2020 Intel Corporation
 * SPDX-License-Identifier: Apache-2.0
 */

#include <zephyr/kernel.h>
#include <zephyr/fs/fs.h>
#include <zephyr/storage/disk_access.h>
#include <ff.h>

#include <sys/types.h>

/* the RAM disk of app.overlay */
#define DISK "RAM"
#define SECTOR_SIZE 512
#define SECTOR_COUNT 128

static FATFS fat_fs;
static struct fs_mount_t mp = {
	.type = FS_FATFS,
	.fs_data = &fat_fs,
	.mnt_point = "/" DISK ":",
	/* a broken image fails to mount, it is not formatted */
	.flags = FS_MOUNT_FLAG_NO_FORMAT,
};

void target_init()
{
	disk_access_init(DISK);
}

ssize_t target_entry(const char *buf, size_t len)
{
	struct fs_dir_t dir;
	struct fs_dirent entry;

	/* whole sectors only: the rest of the disk keeps the zeroes of the snapshot */
	disk_access_write(DISK, buf, 0, MIN(len / SECTOR_SIZE, SECTOR_COUNT));

	if (fs_mount(&mp) != 0) {
		return 0;
	}

	fs_dir_t_init(&dir);
	if (fs_opendir(&dir, mp.mnt_point) == 0) {
		while (fs_readdir(&dir, &entry) == 0 && entry.name[0] != 0) {
		}
		fs_closedir(&dir);
	}

	fs_unmount(&mp);
	return 0;
}
