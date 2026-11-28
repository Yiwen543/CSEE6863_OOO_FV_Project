/////////////////////////////////////////////////////////////////////////
//                                                                     //
//   Modulename :  stage_complete.sv                                   //
//                                                                     //
//  Description :  Dedicated complete stage for the OoO pipeline.      //
//                 Captures EX results and rebroadcasts them to ROB,    //
//                 RS, and issue logic as the single completion bus.    //
//                                                                     //
/////////////////////////////////////////////////////////////////////////
`include "verilog/sys_defs.svh"

module stage_complete (
    input  logic         clock,
    input  logic         reset,
    input  logic         flush,
    input  EX_CDB_PACKET ex_cdb_in,

    output logic         complete_valid,

    output logic         rob_complete_valid,
    output logic [$clog2(`ROB_SZ)-1:0] rob_complete_tag,
    output logic [31:0]  rob_complete_value,
    output logic         rob_complete_branch_taken,
    output logic [31:0]  rob_complete_branch_target,

    output logic         rs_complete_valid,
    output logic [$clog2(`ROB_SZ)-1:0] rs_complete_tag,
    output logic [31:0]  rs_complete_value,

    output logic         issue_complete_valid,
    output logic [$clog2(`ROB_SZ)-1:0] issue_complete_tag,
    output logic [31:0]  issue_complete_value,

    output EX_CDB_PACKET complete_pkt_out
);

    always_comb begin
        complete_pkt_out = ex_cdb_in;
        complete_valid   = ex_cdb_in.valid;

        rob_complete_valid         = ex_cdb_in.valid;
        rob_complete_tag           = ex_cdb_in.dest_tag;
        rob_complete_value         = ex_cdb_in.result;
        rob_complete_branch_taken  = ex_cdb_in.branch_taken;
        rob_complete_branch_target = ex_cdb_in.branch_target;

        rs_complete_valid = ex_cdb_in.valid;
        rs_complete_tag   = ex_cdb_in.dest_tag;
        rs_complete_value = ex_cdb_in.result;

        issue_complete_valid = ex_cdb_in.valid;
        issue_complete_tag   = ex_cdb_in.dest_tag;
        issue_complete_value = ex_cdb_in.result;
    end

endmodule
