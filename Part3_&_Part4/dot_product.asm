# Part 3: dot product of four signed 32-bit elements.
# Byte addresses: A = 0, B = 16, result = 2000, DONE = 2004.
# The result uses the core's 32-bit arithmetic. DONE is 1 after the result store.
# instructionmemory.txt uses the opcode map in mips_single_cycle/cntrlr.v.
#
# $1, $2: vector pointers   $3: pairs remaining   $4: running sum
# $5: signed addend         $6: signed counter   $7: sign of B[i]
# $8: counter step          $9: DONE value

    addi $1, $0, 0
    addi $2, $0, 16
    addi $3, $0, 4
    add  $4, $0, $0
    addi $9, $0, 1

next_pair:
    lw   $5, 0($1)
    lw   $6, 0($2)
    # These three independent instructions separate the load of $6 from beq.
    addi $1, $1, 4
    addi $2, $2, 4
    addi $3, $3, -1
    beq  $6, $0, finish_pair

    slt  $7, $6, $0
    addi $8, $0, -1
    nop
    nop
    beq  $7, $0, accumulate

    # A negative B[i] adds -A[i] and counts upward toward zero.
    addi $8, $0, 1
    sub  $5, $0, $5
    nop
    nop

accumulate:
    add  $6, $6, $8
    add  $4, $4, $5
    # The sum update and these two NOPs separate the counter update from bne.
    nop
    nop
    bne  $6, $0, accumulate

finish_pair:
    bne  $3, $0, next_pair
    sw   $4, 2000($0)
    sw   $9, 2004($0)

halt:
    beq  $0, $0, halt
    nop
    nop
