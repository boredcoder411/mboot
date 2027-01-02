#include "elf.h"
#include "dev/serial.h"
#include "fat16.h"
#include "mem.h"
#include "scheduler.h"
#include "vfs.h"

#define ELF_CLASS_32 1
#define ELF_DATA_LSB 1
#define ELF_VERSION_CURRENT 1
#define ELF_TYPE_EXEC 2
#define ELF_MACHINE_386 3
#define ELF_USER_MIN_ADDRESS 0x01000000U
#define ELF_USER_MAX_ADDRESS 0xFFFFF000U
#define ELF_PF_EXECUTE 0x1

typedef struct {
  void *data;
  user_segment_t *segments;
  int segment_count;
  uint32_t entry;
} elf_image_t;

static void release_elf_image(elf_image_t *image) {
  if (!image)
    return;
  kfree(image->segments);
  kfree(image->data);
  image->segments = NULL;
  image->data = NULL;
}

static int read_elf_image(const char *path, elf_image_t *image) {
  int file = file_open(path);
  if (file < 0) {
    INFO("ELF", "error: could not find %s", path);
    return -1;
  }

  int size = fat16_get_size(file);
  if (size < (int)sizeof(Elf32_Ehdr)) {
    file_close(file);
    INFO("ELF", "error: %s is too small to contain an ELF header", path);
    return -1;
  }

  void *data = kmalloc((uint32_t)size);
  if (!data) {
    file_close(file);
    return -1;
  }
  int bytes_read = file_read(file, (size_t)size, data);
  int close_result = file_close(file);
  if (bytes_read != size || close_result < 0) {
    kfree(data);
    INFO("ELF", "error: failed reading or closing %s", path);
    return -1;
  }

  Elf32_Ehdr *eh = (Elf32_Ehdr *)data;
  if (eh->magic != ELF_MAGIC || eh->class != ELF_CLASS_32 ||
      eh->data != ELF_DATA_LSB || eh->version != ELF_VERSION_CURRENT ||
      eh->type != ELF_TYPE_EXEC || eh->machine != ELF_MACHINE_386 ||
      eh->version2 != ELF_VERSION_CURRENT || eh->ehsize < sizeof(*eh) ||
      eh->phentsize != sizeof(Elf32_Phdr) || eh->phnum == 0 ||
      eh->phoff > (uint32_t)size ||
      eh->phnum > ((uint32_t)size - eh->phoff) / sizeof(Elf32_Phdr)) {
    kfree(data);
    INFO("ELF", "error: %s has an invalid ELF32 header", path);
    return -1;
  }

  user_segment_t *segments =
      (user_segment_t *)kmalloc((uint32_t)eh->phnum * sizeof(*segments));
  if (!segments) {
    kfree(data);
    return -1;
  }

  Elf32_Phdr *ph = (Elf32_Phdr *)((uint8_t *)data + eh->phoff);
  int segment_count = 0;
  int entry_is_executable = 0;
  for (uint32_t i = 0; i < eh->phnum; i++) {
    if (ph[i].type != PT_LOAD)
      continue;

    if (ph[i].filesz > ph[i].memsz || ph[i].offset > (uint32_t)size ||
        ph[i].filesz > (uint32_t)size - ph[i].offset ||
        ph[i].vaddr > UINT32_MAX - ph[i].memsz ||
        ph[i].vaddr + ph[i].memsz > ELF_USER_MAX_ADDRESS) {
      kfree(segments);
      kfree(data);
      INFO("ELF", "error: %s has an out-of-bounds load segment", path);
      return -1;
    }

    if (ph[i].memsz == 0 || ph[i].vaddr < ELF_USER_MIN_ADDRESS)
      continue;

    segments[segment_count++] = (user_segment_t){
        .vaddr = ph[i].vaddr,
        .filesz = ph[i].filesz,
        .memsz = ph[i].memsz,
        .data = (uint8_t *)data + ph[i].offset,
    };
    if ((ph[i].flags & ELF_PF_EXECUTE) && eh->entry >= ph[i].vaddr &&
        eh->entry - ph[i].vaddr < ph[i].memsz) {
      entry_is_executable = 1;
    }
  }

  if (segment_count == 0 || !entry_is_executable) {
    kfree(segments);
    kfree(data);
    INFO("ELF", "error: %s has no valid executable entry segment", path);
    return -1;
  }

  image->data = data;
  image->segments = segments;
  image->segment_count = segment_count;
  image->entry = eh->entry;
  INFO("ELF", "%s loaded (%d bytes, %d segments)", path, size,
       segment_count);
  return 0;
}

int spawn_elf(const char *path, int argc, char **argv, int tty) {
  elf_image_t image = {0};
  if (read_elf_image(path, &image) < 0)
    return -1;

  int pid = create_user_task_from_segments(
      image.entry, image.segments, image.segment_count, argc, argv, tty);
  release_elf_image(&image);
  return pid;
}

uint32_t exec_elf(const char *path, int argc, char **argv, int tty,
                  registers_t *r) {
  elf_image_t image = {0};
  if (read_elf_image(path, &image) < 0)
    return 0;

  uint32_t new_sp = scheduler_exec_replace(
      image.entry, image.segments, image.segment_count, argc, argv, tty, r);
  release_elf_image(&image);
  return new_sp;
}
