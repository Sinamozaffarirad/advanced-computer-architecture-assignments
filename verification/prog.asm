    addi $t0, $zero, 0
    addi $t1, $zero, 2000
    addi $t2, $zero, 8
    add  $t4, $zero, $zero
loop:
    lw   $t5, 0 ($t0)
    slt  $t6, $t5, $zero
    bne  $t6, $zero, skip
    add  $t4, $t4, $t5
skip:
    addi $t0, $t0, 4
    addi $t2, $t2, -1
    bne  $t2, $zero, loop
    sw   $t4, 0 ($t1)
    addi $t7, $zero, 1
    sw   $t7, 4 ($t1)
halt:
    beq  $zero, $zero, halt
