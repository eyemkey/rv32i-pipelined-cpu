`timescale 1ns / 1ps
`default_nettype none

// Shared testbench helpers: count checks, count failures, and track which cases were exercised.
package tb_pkg;

    int unsigned checks = 0;
    int unsigned errors = 0;
    int unsigned case_counts[string];

    // === compares x as a real value, so an unknown output fails instead of slipping through.
    function automatic void check(input string what, input logic [31:0] got,
                                  input logic [31:0] expected);
        checks++;
        if (got !== expected) begin
            errors++;
            if (errors <= 10)
                $display("  FAIL %s: got %h, expected %h (t=%0t)", what, got, expected, $time);
        end
    endfunction

    // Coverage: declare every case that must happen, then hit it when it does.
    function automatic void declare_bin(input string name);
        case_counts[name] = 0;
    endfunction

    function automatic void hit(input string name);
        if (case_counts.exists(name) == 0) $fatal(1, "bin %s was never declared", name);
        case_counts[name]++;
    endfunction

    // Call once at the end. A case that never happened is a failure, because it was never tested.
    function automatic void finish_test(input string name);
        foreach (case_counts[b])
        if (case_counts[b] == 0) begin
            errors++;
            $display("  FAIL never exercised: %s", b);
        end
        if (checks == 0) $fatal(1, "%s: no checks ran", name);
        if (errors != 0) $fatal(1, "%s: %0d failures in %0d checks", name, errors, checks);
        $display("PASS %s (%0d checks, %0d cases covered)", name, checks, case_counts.num());
        $finish;
    endfunction

endpackage

`default_nettype wire
