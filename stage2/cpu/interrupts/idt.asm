; Assembly helpers for installing the interrupt descriptor table.
[bits 32]
[global idt_load]
[global syscall_handler]
[extern syscall_dispatch]
[extern scheduler_activate_exec]

%macro pusha_c 0
    push eax
    push ebx
    push ecx
    push edx
    push ebp
    push esi
    push edi
%endmacro

%macro popa_c 0
    pop edi
    pop esi
    pop ebp
    pop edx
    pop ecx
    pop ebx
    pop eax
%endmacro

idt_load:
  mov eax, [esp + 4]
  lidt [eax]
  ret

; Create the same register-frame shape as an IRQ. The C dispatcher returns
; the frame to restore; exec can return a different frame for the new image.
syscall_handler:
    push 0
    push 0
    pusha_c
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax

    push esp
    call syscall_dispatch
    add esp, 4
    mov esp, eax
    ; exec returns a frame in the replacement image. Switch CR3 only after
    ; moving to that frame's stack, then release the old address space.
    sub esp, 4
    call scheduler_activate_exec
    add esp, 4

    popa_c
    add esp, 8
    iret
