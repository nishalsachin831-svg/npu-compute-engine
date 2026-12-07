# 8x8 INT8 Systolic Array NPU

SystemVerilog implementation of an 8x8 INT8 systolic-array NPU with INT32 accumulation and INT8 requantization.

## Modules
- systolic_pe.sv
- systolic_array.sv
- requant.sv
- systolic_array_requant.sv

## Verification
Both 8x8 testbenches passed using Icarus Verilog. Integrated verification: 8 scenarios, zero errors.
