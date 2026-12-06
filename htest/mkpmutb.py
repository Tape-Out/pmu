"""pmu behavior testbench generator."""
import json
import pathlib
import sys

out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
out.mkdir(parents=True, exist_ok=True)
cfg = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
label = cfg.get("label", "")
knobs = cfg.get("knobs", {})
domains = int(knobs.get("domains", 4))
retention = bool(knobs.get("retention", False))
wakeup = bool(knobs.get("wakeup", True))
lock = bool(knobs.get("lock", False))

cap_val = domains | ((1 if retention else 0) << 8) | ((1 if wakeup else 0) << 9) | ((1 if lock else 0) << 10)
feats = (f"retention: {'True' if retention else 'False'}, "
         f"wakeup: {'True' if wakeup else 'False'}, "
         f"lock: {'True' if lock else 'False'}")

ret_tests = ""
if retention and domains >= 2:
    ret_tests = """
    // Retention test on domain 1
    wr(8'h0C, 32'h2); // ret_en = domain 1
    wr(8'h00, 32'h1); // power down domain 1
    repeat (10) noAction;
    action
      if (d.pins.ret_en[1] != 1 || d.pins.pwr_en[1] != 1 || d.pins.rst_n[1] != 0) begin
        $display("FAIL retention state pwr=%b ret=%b rst=%b", d.pins.pwr_en, d.pins.ret_en, d.pins.rst_n);
        bad <= True;
      end
    endaction
    wr(8'h0C, 32'h0);
    repeat (3) noAction;
"""

wake_tests = ""
if wakeup:
    wake_dom = "32'h2" if domains >= 2 else "32'h1"
    wake_chk = """
    action
      if (d.pins.rst_n[1] != 1) begin
        $display("FAIL wakeup did not wake domain 1 rst_n=%b", d.pins.rst_n);
        bad <= True;
      end
    endaction
""" if domains >= 2 else ""
    wake_tests = f"""
    // Wakeup test
    wr(8'h10, 32'h1); // wake_en = bit 0
    wr(8'h18, {wake_dom});
    wakePin <= 8'h01;
    repeat (2) noAction;
    wakePin <= 8'h00;
    repeat (12) noAction;
    rdCheck(8'h14, 32'h1); // wake_sts
{wake_chk}
    wr(8'h14, 32'h1); // W1C wake_sts
    rdCheck(8'h14, 32'h0);
"""

lock_tests = ""
if lock:
    lock_tests = """
    // Lock test
    wr(8'h34, 32'h1234_5678); // lock
    rdCheck(8'h38, 32'h1);
    wr(8'h08, 32'h0000_0505); // blocked
    rdCheck(8'h08, 32'h0000_0202);
    wr(8'h34, 32'h504D_554B); // unlock key
    rdCheck(8'h38, 32'h0);
    wr(8'h08, 32'h0000_0101); // allowed
    rdCheck(8'h08, 32'h0000_0101);
    wr(8'h08, 32'h0000_0202); // restore
"""

seq_tests = ""
if domains >= 2:
    seq_tests = """
    // Power up domain 1 with ack handshake
    wr(8'h08, 32'h0001_0101); // ack_en=1, pwr_wait=1, iso_wait=1
    wr(8'h00, 32'h3); // request domain 0 and 1
    repeat (3) noAction;
    action
      if (d.pins.pwr_en[1] != 1 || d.pins.iso_n[1] != 0 || d.pins.rst_n[1] != 0) begin
        $display("FAIL waiting ack pwr=%b iso=%b rst=%b", d.pins.pwr_en, d.pins.iso_n, d.pins.rst_n);
        bad <= True;
      end
    endaction
    ackPin <= (1 << 1) | 1;
    repeat (6) noAction;
    action
      if (d.pins.rst_n[1] != 1 || d.pins.iso_n[1] != 1) begin
        $display("FAIL domain 1 did not turn on pwr=%b iso=%b rst=%b", d.pins.pwr_en, d.pins.iso_n, d.pins.rst_n);
        bad <= True;
      end
    endaction
    // Power down domain 1
    wr(8'h00, 32'h1);
    repeat (5) noAction;
    ackPin <= 1;
    repeat (4) noAction;
    action
      if (d.pins.pwr_en[1] != 0 || d.pins.rst_n[1] != 0) begin
        $display("FAIL domain 1 did not power down pwr=%b rst=%b", d.pins.pwr_en, d.pins.rst_n);
        bad <= True;
      end
    endaction
    wr(8'h08, 32'h0000_0202); // restore
"""

TEMPLATE = """package Pmu@L@Tb;

import StmtFSM::*;
import RegIf::*;
import Pmu::*;

(* synthesize *)
module mkPmu@L@Tb(Empty);
  PmuIfc#(8, 32, @DOMAINS@) d <- mkPmu(PmuCfg { @FEATS@ });
  Reg#(Bool) bad <- mkReg(False);
  Reg#(Bit#(@DOMAINS@)) ackPin <- mkReg(1);
  Reg#(Bit#(8)) wakePin <- mkReg(0);
  Reg#(Bit#(4)) nmiPin <- mkReg(0);

  rule drive_pins;
    d.pins.pwr_ack(ackPin);
    d.pins.wake_in(wakePin);
    d.pins.nmi_in(nmiPin);
  endrule

  function Stmt wr(Bit#(8) a, Bit#(32) v);
    return (seq action
      let x <- d.regs.access(RegReq { addr: a, write: True, wdata: v, wstrb: 4'hF });
      if (x.err) begin
        $display("FAIL wr %02h err", a);
        bad <= True;
      end
    endaction endseq);
  endfunction

  function Stmt rdCheck(Bit#(8) a, Bit#(32) exp);
    return (seq action
      let x <- d.regs.access(RegReq { addr: a, write: False, wdata: 0, wstrb: 4'hF });
      if (x.err || x.rdata != exp) begin
        $display("FAIL rd %02h got %08h (err %0d) want %08h", a, x.rdata, x.err, exp);
        bad <= True;
      end
    endaction endseq);
  endfunction

  Stmt test = seq
    // IDs
    rdCheck(8'hF4, 32'h0600_000F);
    rdCheck(8'hF8, 32'h@CAP@);
    rdCheck(8'hFC, 32'h0001_0000);

    // Domain 0 resets ON
    action
      if (d.pins.pwr_en[0] != 1 || d.pins.iso_n[0] != 1 || d.pins.rst_n[0] != 1) begin
        $display("FAIL domain 0 not ON at reset");
        bad <= True;
      end
    endaction

    @SEQ_TESTS@
    @RET_TESTS@
    @WAKE_TESTS@

    // NMI test
    nmiPin <= 4'h2;
    repeat (2) noAction;
    nmiPin <= 4'h0;
    repeat (2) noAction;
    action
      if (d.pins.nmi_o != 1) begin
        $display("FAIL nmi_o did not assert");
        bad <= True;
      end
    endaction
    rdCheck(8'h1C, 32'h000F_0002);
    wr(8'h1C, 32'h2); // W1C
    repeat (2) noAction;
    action
      if (d.pins.nmi_o != 0) begin
        $display("FAIL nmi_o did not clear");
        bad <= True;
      end
    endaction

    // IRQ_SET / IRQ_CLR
    wr(8'h2C, 32'h7); // clear all
    wr(8'h24, 32'h7); // enable all
    wr(8'h30, 32'h5); // set bits 0 and 2
    repeat (2) noAction;
    action
      if (!d.irq) begin
        $display("FAIL irq_set did not raise irq");
        bad <= True;
      end
    endaction
    wr(8'h2C, 32'h5);
    repeat (2) noAction;
    action
      if (d.irq) begin
        $display("FAIL irq_clr did not clear irq");
        bad <= True;
      end
    endaction

    @LOCK_TESTS@
  endseq;

  FSM fsm <- mkFSM(test);
  Reg#(Bool) started <- mkReg(False);

  rule go (!started);
    started <= True;
    fsm.start;
  endrule

  rule fin (started && fsm.done);
    if (bad) $display("FAILED");
    else $display("PASS pmu: domains=@DOMAINS@");
    $finish(bad ? 1 : 0);
  endrule
endmodule

endpackage
"""

txt = (TEMPLATE.replace("@L@", label)
       .replace("@DOMAINS@", str(domains))
       .replace("@FEATS@", feats)
       .replace("@CAP@", f"{cap_val:08X}")
       .replace("@SEQ_TESTS@", seq_tests)
       .replace("@RET_TESTS@", ret_tests)
       .replace("@WAKE_TESTS@", wake_tests)
       .replace("@LOCK_TESTS@", lock_tests))

(out / f"Pmu{label}Tb.bsv").write_text(txt, encoding="utf-8")
print(f"  pmu tb ready: domains={domains} retention={retention} wakeup={wakeup} lock={lock}")
