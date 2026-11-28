.section .rodata
.balign 4
.global chime_start, chime_start_end
chime_start:
.incbin "src/chimes/start.pcm"
chime_start_end:
.balign 4
.global chime_half, chime_half_end
chime_half:
.incbin "src/chimes/half.pcm"
chime_half_end:
.balign 4
.global chime_ten, chime_ten_end
chime_ten:
.incbin "src/chimes/ten.pcm"
chime_ten_end:
.balign 4
.global chime_finish, chime_finish_end
chime_finish:
.incbin "src/chimes/finish.pcm"
chime_finish_end:
