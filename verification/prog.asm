; ---------------------------------------------------------------
; ACA CA2 - Part 1 verification program
; Sum all elements of A[] that are STRICTLY GREATER THAN ZERO.
;   A = {5, -2, 8, -4, 3, 0, -1, 6}   ->  result = 5+8+3+6 = 22
; Data memory: A[] starts at byte address 0 (8 words, 32 bytes)
;   mem[2000] = result,  mem[2004] = 1 (done flag)
; No software NOPs: all hazards are handled by hardware.
; ---------------------------------------------------------------

; ---- setup: pointers and loop counter ----
        addi $t0, $zero, 0  ; $t0 = address of A[0] (A[] starts at word 0)
        addi $t1, $zero, 2000  ; $t1 = address for result / done flag
        addi $t2, $zero, 8  ; $t2 = number of elements
        add  $t4, $zero, $zero  ; $t4 = running sum = 0

; ---- main loop over the array ----
loop:
        lw   $t5, 0 ($t0)  ; $t5 = A[i]
        slt  $t6, $zero, $t5  ; $t6 = (0 < A[i]) ? 1 : 0  (strictly positive)
        beq  $t6, $zero, skip  ; if A[i] <= 0 -> do not add it
        add  $t4, $t4, $t5  ; sum += A[i]
skip:
        addi $t0, $t0, 4  ; advance pointer to A[i+1]
        addi $t2, $t2, -1  ; decrement element counter
        bne  $t2, $zero, loop  ; repeat while counter != 0

; ---- store result and done flag ----
        sw   $t4, 0 ($t1)  ; mem[2000] = sum
        addi $t7, $zero, 1  ; $t7 = 1
        sw   $t7, 4 ($t1)  ; mem[2004] = 1 (done)

; ---- halt: infinite self-branch ----
halt:
        beq  $zero, $zero, halt  ; spin forever
