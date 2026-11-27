; ATTICTEST: comprueba la RAM attic del MEGA65 ($8000000-$87FFFFF, 8 MB)
; Escribe y relee 256 bytes al principio y al final de cada MB y avisa
; si dos MB distintos devuelven lo mismo (memoria repetida).
!cpu m65
!to "attictest.prg", cbm
* = $2001
        !word bas_end, 10
        !byte $9e
        !text "8205"
        !byte 0
bas_end !word 0
        ; $200d
start   sei
        lda #0
        sta errors
        sta errors+1
        lda #>zp
        tab                     ; base page propia (dentro del programa)
        ; ---- escribir: en cada MB m (0-7), 2 bloques de 256 bytes
        ldx #0                  ; x = MB
wloop   jsr setptr_lo
        jsr fill
        jsr setptr_hi
        jsr fill
        inx
        cpx #8
        bne wloop
        ; ---- leer y comprobar
        ldx #0
rloop   jsr setptr_lo
        jsr check
        jsr setptr_hi
        jsr check
        inx
        cpx #8
        bne rloop
        lda #0
        tab
        cli
        ; ---- resultado
        ldy #0
-       lda msg_title,y
        beq +
        jsr $ffd2
        iny
        bne -
+       lda errors
        ora errors+1
        bne bad
        ldy #0
-       lda msg_ok,y
        beq +
        jsr $ffd2
        iny
        bne -
+       rts
bad     ldy #0
-       lda msg_bad,y
        beq +
        jsr $ffd2
        iny
        bne -
+       lda errors+1
        jsr hexout
        lda errors
        jsr hexout
        lda #13
        jmp $ffd2

; puntero = $08000000 + MB*$100000 (+ $FFF00 en el bloque alto)
setptr_lo
        lda #0
        sta <ptr
        sta <ptr+1
        bra setmb
setptr_hi
        lda #$00
        sta <ptr
        lda #$ff
        sta <ptr+1
setmb   txa
        asl
        asl
        asl
        asl
        sta <ptr+2              ; MB*$10 en el byte 2 -> MB*$100000
        lda <ptr+1
        cmp #$ff
        bne +
        lda <ptr+2
        ora #$0f                ; bloque alto: +$F0000 -> $xFFF00
        sta <ptr+2
+       lda #$08
        sta <ptr+3
        rts

; patrón: byte z del MB x = z EOR (x*$25+$5a) EOR alto/bajo
pattern stx <tmp
        txa
        asl
        asl
        asl
        clc
        adc <tmp
        adc <tmp
        adc <tmp
        adc <tmp
        adc <tmp                ; x*13 (variar por MB)
        eor #$5a
        eor <ptr+1              ; distinto en bloque alto/bajo
        sta <pat
        rts

fill    jsr pattern
        ldz #0
-       tza
        eor <pat
        sta [ptr],z
        inz
        bne -
        rts

check   jsr pattern
        ldz #0
-       tza
        eor <pat
        sta <tmp
        lda [ptr],z
        cmp <tmp
        beq +
        inc errors
        bne +
        inc errors+1
+       inz
        bne -
        rts

hexout  pha
        lsr
        lsr
        lsr
        lsr
        jsr nib
        pla
        and #$0f
nib     cmp #10
        bcc +
        adc #6
+       adc #$30
        jmp $ffd2

msg_title !pet 13, "attic ram test ($8000000, 8 mb)", 13, 0
msg_ok    !pet "ok: 16 bloques de 256 bytes correctos", 13, 0
msg_bad   !pet "errores: $", 0
errors    !word 0

        !align 255, 0
zp
ptr     = 0
tmp     = 4
pat     = 5
        !fill 256, 0
