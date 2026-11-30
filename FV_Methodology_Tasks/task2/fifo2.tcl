# Task 2 -- Jasper FPV setup for the two-FIFO miter
clear -all
analyze -sv12 fifo.sv fifo_buggy.sv two_fifo_wrapper.sv
elaborate -top TWOFIFOWRAPPER
clock clk
reset rst
prove -all
report
