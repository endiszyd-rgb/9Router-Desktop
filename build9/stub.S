.intel_syntax noprefix
.section .text
.global _start
_start:
  sub rsp, 0x78
  xor ecx,ecx
  lea rdx,[rip+modulebuf]
  mov r8d,4096
  call QWORD PTR [rip+iat_GetModuleFileNameW]
  test eax,eax
  jz failure
  cmp eax,4096
  jae failure
  lea rcx,[rip+envexe]
  lea rdx,[rip+modulebuf]
  call QWORD PTR [rip+iat_SetEnvironmentVariableW]
  test eax,eax
  jz failure
  call QWORD PTR [rip+iat_GetCommandLineW]
  mov rdx,rax
  lea rcx,[rip+envargs]
  call QWORD PTR [rip+iat_SetEnvironmentVariableW]
  test eax,eax
  jz failure
  lea rcx,[rip+pspath]
  mov edx,1024
  call QWORD PTR [rip+iat_GetSystemDirectoryW]
  test eax,eax
  jz failure
  cmp eax,950
  jae failure
  lea rdi,[rip+pspath]
  lea rdi,[rdi+rax*2]
  lea rsi,[rip+pssuffix]
  mov ecx, OFFSET FLAT:pssuffixchars
  rep movsw
  lea rcx,[rip+pspath]
  lea rdx,[rip+cmdline]
  xor r8d,r8d
  xor r9d,r9d
  mov QWORD PTR [rsp+0x20],0
  mov QWORD PTR [rsp+0x28],0x08000000
  mov QWORD PTR [rsp+0x30],0
  mov QWORD PTR [rsp+0x38],0
  lea rax,[rip+startupinfo]
  mov QWORD PTR [rsp+0x40],rax
  lea rax,[rip+processinfo]
  mov QWORD PTR [rsp+0x48],rax
  call QWORD PTR [rip+iat_CreateProcessW]
  test eax,eax
  jz failure
  mov rcx,QWORD PTR [rip+processinfo+8]
  call QWORD PTR [rip+iat_CloseHandle]
  mov rcx,QWORD PTR [rip+processinfo]
  mov edx,0xffffffff
  call QWORD PTR [rip+iat_WaitForSingleObject]
  mov rcx,QWORD PTR [rip+processinfo]
  lea rdx,[rip+exitcode]
  call QWORD PTR [rip+iat_GetExitCodeProcess]
  mov rcx,QWORD PTR [rip+processinfo]
  call QWORD PTR [rip+iat_CloseHandle]
  mov ecx,DWORD PTR [rip+exitcode]
  call QWORD PTR [rip+iat_ExitProcess]
failure:
  xor ecx,ecx
  lea rdx,[rip+errtext]
  lea r8,[rip+errtitle]
  mov r9d,0x10
  call QWORD PTR [rip+iat_MessageBoxW]
  mov ecx,1
  call QWORD PTR [rip+iat_ExitProcess]
  ud2

.org 0x1000
cmdline: .incbin "cmdline.bin"
envexe: .incbin "envexe.bin"
envargs: .incbin "envargs.bin"
pssuffix: .incbin "pssuffix.bin"
.set pssuffixchars,(.-pssuffix)/2
errtitle: .incbin "errtitle.bin"
errtext: .incbin "errtext.bin"
.balign 16
startupinfo: .long 104
.zero 100
processinfo: .zero 24
exitcode: .long 1
.balign 16
modulebuf: .zero 8192
pspath: .zero 2048

.org 0x1f000
idata_start:
.long ilt_kernel-_start+0x1000,0,0,dll_kernel-_start+0x1000,iat_kernel-_start+0x1000
.long ilt_user-_start+0x1000,0,0,dll_user-_start+0x1000,iat_user-_start+0x1000
.zero 20
.balign 8
ilt_kernel:
.quad hint_GetModuleFileNameW-_start+0x1000
.quad hint_SetEnvironmentVariableW-_start+0x1000
.quad hint_GetCommandLineW-_start+0x1000
.quad hint_GetSystemDirectoryW-_start+0x1000
.quad hint_CreateProcessW-_start+0x1000
.quad hint_CloseHandle-_start+0x1000
.quad hint_WaitForSingleObject-_start+0x1000
.quad hint_GetExitCodeProcess-_start+0x1000
.quad hint_ExitProcess-_start+0x1000
.quad 0
ilt_user:
.quad hint_MessageBoxW-_start+0x1000
.quad 0
iat_kernel:
iat_GetModuleFileNameW: .quad hint_GetModuleFileNameW-_start+0x1000
iat_SetEnvironmentVariableW: .quad hint_SetEnvironmentVariableW-_start+0x1000
iat_GetCommandLineW: .quad hint_GetCommandLineW-_start+0x1000
iat_GetSystemDirectoryW: .quad hint_GetSystemDirectoryW-_start+0x1000
iat_CreateProcessW: .quad hint_CreateProcessW-_start+0x1000
iat_CloseHandle: .quad hint_CloseHandle-_start+0x1000
iat_WaitForSingleObject: .quad hint_WaitForSingleObject-_start+0x1000
iat_GetExitCodeProcess: .quad hint_GetExitCodeProcess-_start+0x1000
iat_ExitProcess: .quad hint_ExitProcess-_start+0x1000
.quad 0
iat_user:
iat_MessageBoxW: .quad hint_MessageBoxW-_start+0x1000
.quad 0
dll_kernel: .asciz "KERNEL32.dll"
dll_user: .asciz "USER32.dll"
.macro hint name
.balign 2
hint_\name: .short 0
.asciz "\name"
.endm
hint GetModuleFileNameW
hint SetEnvironmentVariableW
hint GetCommandLineW
hint GetSystemDirectoryW
hint CreateProcessW
hint CloseHandle
hint WaitForSingleObject
hint GetExitCodeProcess
hint ExitProcess
hint MessageBoxW
.org 0x20000
