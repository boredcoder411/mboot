CC := $(shell for p in /opt/homebrew/opt/llvm/bin/clang /usr/local/opt/llvm/bin/clang /opt/homebrew/bin/clang /usr/local/bin/clang; do if [ -x "$$p" ]; then echo "$$p"; exit; fi; done; command -v clang 2>/dev/null || command -v cc 2>/dev/null)
LD := $(shell for p in /opt/homebrew/bin/ld.lld /usr/local/bin/ld.lld /opt/homebrew/opt/llvm/bin/ld.lld /usr/local/opt/llvm/bin/ld.lld; do if [ -x "$$p" ]; then echo "$$p"; exit; fi; done; command -v ld.lld 2>/dev/null || command -v ld 2>/dev/null)
OBJCOPY := $(shell for p in /opt/homebrew/opt/llvm/bin/llvm-objcopy /usr/local/opt/llvm/bin/llvm-objcopy /opt/homebrew/bin/llvm-objcopy /usr/local/bin/llvm-objcopy; do if [ -x "$$p" ]; then echo "$$p"; exit; fi; done; command -v llvm-objcopy 2>/dev/null || command -v objcopy 2>/dev/null)

DEBUG ?= 0

CFLAGS = -target i386-elf -ffreestanding -fno-pic -fno-pie -mno-red-zone \
         -Wall -Wextra -Werror -c -Iinc/ -Os \
         -ffunction-sections -fdata-sections -flto
LDFLAGS = -m elf_i386 -T link.ld -nostdlib -static --gc-sections -o kernel.elf
USER_CFLAGS = -target i386-elf -m32 -ffreestanding -nostdlib -fno-pic \
              -Iuser/include -Os -g0 -ffunction-sections -fdata-sections
USER_LDFLAGS = -m elf_i386 --nmagic --gc-sections --strip-all -static
LIBC_LDFLAGS = -m elf_i386 --nmagic --strip-all -static

ifeq ($(DEBUG),1)
CFLAGS += -g
else
CFLAGS += -g0
endif

BUILD = build

all: stage2 stage1 file_transforms image

CFLAGS += -DALLOC_DBG

$(BUILD):
	mkdir -p $(BUILD)

stage1: stage1/boot.asm kernel.bin | $(BUILD)
	nasm -f bin stage1/boot.asm -o boot.bin

stage2: stage2/start_loader.asm stage2/loader.c stage2/utils.c stage2/io.c stage2/dev/disk.c stage2/dev/serial.c stage2/fat16.c stage2/cpu/cpuid.c stage2/cpu/interrupts/idt.c stage2/cpu/interrupts/isr.asm stage2/cpu/interrupts/isr.c stage2/cpu/interrupts/irq.asm stage2/cpu/interrupts/irq.c stage2/cpu/pic/pic.c stage2/cpu/pit/pit.c stage2/dev/keyboard.c stage2/dev/tty.c stage2/mem.c stage2/paging.c stage2/dev/rtc.c stage2/dev/pci.c stage2/dev/pci_devices.c stage2/dev/e1k.c stage2/net/eth.c stage2/net/arp.c stage2/net/ipv4.c stage2/net/icmp.c stage2/net/udp.c stage2/net/socket.c stage2/net/net.c stage2/vfs.c stage2/elf.c stage2/cpu/gdt.c stage2/scheduler.c stage2/dev/vga.c stage2/sched_switch.asm | $(BUILD)
	nasm -f elf stage2/start_loader.asm -o $(BUILD)/start_loader.o
	nasm -f elf stage2/cpu/interrupts/idt.asm -o $(BUILD)/idt_s.o
	nasm -f elf stage2/cpu/interrupts/isr.asm -o $(BUILD)/isr_s.o
	nasm -f elf stage2/cpu/interrupts/irq.asm -o $(BUILD)/irq_s.o
	nasm -f elf stage2/elf_trampoline.asm -o $(BUILD)/elf_trampoline.o
	nasm -f elf stage2/sched_switch.asm -o $(BUILD)/sched_switch.o
	
	$(CC) $(CFLAGS) stage2/loader.c -o $(BUILD)/loader.o
	$(CC) $(CFLAGS) stage2/utils.c -o $(BUILD)/utils.o
	$(CC) $(CFLAGS) stage2/io.c -o $(BUILD)/io.o
	$(CC) $(CFLAGS) stage2/dev/disk.c -o $(BUILD)/disk.o
	$(CC) $(CFLAGS) stage2/dev/serial.c -o $(BUILD)/serial.o
	$(CC) $(CFLAGS) stage2/fat16.c -o $(BUILD)/fat16.o
	$(CC) $(CFLAGS) stage2/cpu/cpuid.c -o $(BUILD)/cpuid.o
	$(CC) $(CFLAGS) stage2/cpu/interrupts/idt.c -o $(BUILD)/idt.o
	$(CC) $(CFLAGS) stage2/cpu/interrupts/isr.c -o $(BUILD)/isr.o
	$(CC) $(CFLAGS) stage2/cpu/interrupts/irq.c -o $(BUILD)/irq.o
	$(CC) $(CFLAGS) stage2/cpu/pic/pic.c -o $(BUILD)/pic.o
	$(CC) $(CFLAGS) stage2/cpu/pit/pit.c -o $(BUILD)/pit.o
	$(CC) $(CFLAGS) stage2/dev/keyboard.c -o $(BUILD)/keyboard.o
	$(CC) $(CFLAGS) stage2/dev/tty.c -o $(BUILD)/tty.o
	$(CC) $(CFLAGS) stage2/mem.c -o $(BUILD)/mem.o
	$(CC) $(CFLAGS) stage2/paging.c -o $(BUILD)/paging.o
	$(CC) $(CFLAGS) stage2/dev/rtc.c -o $(BUILD)/rtc.o
	$(CC) $(CFLAGS) stage2/dev/pci.c -o $(BUILD)/pci.o
	$(CC) $(CFLAGS) stage2/dev/pci_devices.c -o $(BUILD)/pci_devices.o
	$(CC) $(CFLAGS) stage2/dev/e1k.c -o $(BUILD)/e1k.o
	$(CC) $(CFLAGS) stage2/net/eth.c -o $(BUILD)/eth.o
	$(CC) $(CFLAGS) stage2/net/arp.c -o $(BUILD)/arp.o
	$(CC) $(CFLAGS) stage2/net/ipv4.c -o $(BUILD)/ipv4.o
	$(CC) $(CFLAGS) stage2/net/icmp.c -o $(BUILD)/icmp.o
	$(CC) $(CFLAGS) stage2/net/udp.c -o $(BUILD)/udp.o
	$(CC) $(CFLAGS) stage2/net/socket.c -o $(BUILD)/socket.o
	$(CC) $(CFLAGS) stage2/net/net.c -o $(BUILD)/net.o
	$(CC) $(CFLAGS) stage2/vfs.c -o $(BUILD)/vfs.o
	$(CC) $(CFLAGS) stage2/elf.c -o $(BUILD)/elf.o
	$(CC) $(CFLAGS) stage2/cpu/gdt.c -o $(BUILD)/gdt.o
	$(CC) $(CFLAGS) stage2/scheduler.c -o $(BUILD)/scheduler.o
	$(CC) $(CFLAGS) stage2/dev/vga.c -o $(BUILD)/vga.o

	$(LD) $(LDFLAGS) \
		$(BUILD)/start_loader.o \
		$(BUILD)/loader.o \
		$(BUILD)/utils.o \
		$(BUILD)/serial.o \
		$(BUILD)/io.o \
		$(BUILD)/disk.o \
		$(BUILD)/fat16.o \
		$(BUILD)/cpuid.o \
		$(BUILD)/idt.o \
		$(BUILD)/idt_s.o \
		$(BUILD)/isr.o \
		$(BUILD)/isr_s.o \
		$(BUILD)/irq.o \
		$(BUILD)/irq_s.o \
		$(BUILD)/pic.o \
		$(BUILD)/pit.o \
		$(BUILD)/keyboard.o \
		$(BUILD)/tty.o \
		$(BUILD)/mem.o \
		$(BUILD)/paging.o \
		$(BUILD)/rtc.o \
		$(BUILD)/pci.o \
		$(BUILD)/pci_devices.o \
		$(BUILD)/e1k.o \
		$(BUILD)/eth.o \
		$(BUILD)/arp.o \
		$(BUILD)/ipv4.o \
		$(BUILD)/icmp.o \
		$(BUILD)/udp.o \
		$(BUILD)/socket.o \
		$(BUILD)/net.o \
		$(BUILD)/vfs.o \
		$(BUILD)/elf.o \
		$(BUILD)/elf_trampoline.o \
		$(BUILD)/gdt.o \
		$(BUILD)/scheduler.o \
		$(BUILD)/sched_switch.o \
		$(BUILD)/vga.o
	
	$(OBJCOPY) --only-keep-debug kernel.elf kernel.sym
	$(OBJCOPY) -O binary kernel.elf kernel.bin
	$(OBJCOPY) --strip-all kernel.elf

image: file_transforms
	@./image.sh test_files/hi.txt build/libc.elf build/test.elf build/lua.elf build/init.elf build/getty.elf build/udp_lua.elf build/socket_echo.elf build/fork_test.elf build/ping.elf $(wildcard test_files/*.lua)

file_transforms: | $(BUILD)
	@echo "Building libc as separate object..."
	$(CC) $(USER_CFLAGS) -c user/src/libc.c -o $(BUILD)/libc.o
	@echo "Building test program as separate object..."
	$(CC) $(USER_CFLAGS) -c test_files/test.c -o $(BUILD)/test.o
	@echo "Building fork test program..."
	$(CC) $(USER_CFLAGS) -c test_files/fork_test.c -o $(BUILD)/fork_test.o
	@echo "Building socket echo test..."
	$(CC) $(USER_CFLAGS) -c test_files/socket_echo.c -o $(BUILD)/socket_echo.o
	@echo "Building init program..."
	$(CC) $(USER_CFLAGS) -c user/src/init.c -o $(BUILD)/init.o
	@echo "Building UDP Lua server..."
	$(CC) $(USER_CFLAGS) -c test_files/udp_lua.c -o $(BUILD)/udp_lua.o
	@echo "Building ping..."
	$(CC) $(USER_CFLAGS) -c test_files/ping.c -o $(BUILD)/ping.o
	@echo "Building getty..."
	$(CC) $(USER_CFLAGS) -c user/src/getty.c -o $(BUILD)/getty.o
	@echo "Building entry points..."
	nasm -f elf user/src/crt0.s -o $(BUILD)/crt0.o
	@echo "Creating libc.elf..."
	$(LD) $(BUILD)/libc.o -Ttext 0x40000000 $(LIBC_LDFLAGS) -o $(BUILD)/libc.elf
	@echo "Creating test.elf..."
	$(LD) $(BUILD)/libc.o $(BUILD)/crt0.o $(BUILD)/test.o -Ttext 0x50000000 -e _start $(USER_LDFLAGS) -o $(BUILD)/test.elf
	@echo "Creating fork_test.elf..."
	$(LD) $(BUILD)/libc.o $(BUILD)/crt0.o $(BUILD)/fork_test.o -Ttext 0x53000000 -e _start $(USER_LDFLAGS) -o $(BUILD)/fork_test.elf
	@echo "Creating socket echo test..."
	$(LD) $(BUILD)/libc.o $(BUILD)/crt0.o $(BUILD)/socket_echo.o -Ttext 0x55000000 -e _start $(USER_LDFLAGS) -o $(BUILD)/socket_echo.elf
	@echo "Creating init.elf..."
	$(LD) $(BUILD)/libc.o $(BUILD)/crt0.o $(BUILD)/init.o -Ttext 0x48000000 -e _start $(USER_LDFLAGS) -o $(BUILD)/init.elf
	@echo "Creating UDP Lua server..."
	$(LD) $(BUILD)/libc.o $(BUILD)/crt0.o $(BUILD)/udp_lua.o -Ttext 0x54000000 -e _start $(USER_LDFLAGS) -o $(BUILD)/udp_lua.elf
	@echo "Creating ping..."
	$(LD) $(BUILD)/libc.o $(BUILD)/crt0.o $(BUILD)/ping.o -Ttext 0x56000000 -e _start $(USER_LDFLAGS) -o $(BUILD)/ping.elf
	@echo "Creating getty..."
	$(LD) $(BUILD)/libc.o $(BUILD)/crt0.o $(BUILD)/getty.o -Ttext 0x47000000 -e _start $(USER_LDFLAGS) -o $(BUILD)/getty.elf
	@echo "Building Lua 5.5.0..."
	$(MAKE) -C user/lua -j4
	cp user/lua/lua $(BUILD)/lua.elf

format:
	@find . -path "./user/lua" -prune -o -type f \( -name "*.c" -o -name "*.h" \) -exec clang-format -i {} +

clean:
	rm -rf $(BUILD)
	$(MAKE) -C user/lua clean
	rm -f *.bin
	rm -f kernel.sym
	rm -f kernel.elf
	rm -f image.img

.PHONY: all clean stage1 stage2 image file_transforms format
