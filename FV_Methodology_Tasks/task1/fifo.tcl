# Task 1 -- Jasper FPV setup for fifo.sv
clear -all
analyze -sv12 fifo.sv
elaborate -top fifo
clock clk
reset rst
prove -all
report
