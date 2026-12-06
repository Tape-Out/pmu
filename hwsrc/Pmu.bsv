package Pmu;

import Vector::*;
import RegIf::*;
import PmuRegs::*;

function Reg#(t) roReg(t init) = interface Reg;
  method t _read = init;
  method Action _write(t _) = noAction;
endinterface;

typedef struct {
  Bool retention;
  Bool wakeup;
  Bool lock;
} PmuCfg;

typedef enum {
  DOM_OFF,
  DOM_PWR_UP,
  DOM_ISO_OFF,
  DOM_ON,
  DOM_RET,
  DOM_RST_DN,
  DOM_ISO_ON,
  DOM_PWR_DN
} DomState deriving (Bits, Eq);

interface PmuPins#(numeric type domains);
  (* always_ready, result = "pwr_en" *) method Bit#(domains) pwr_en;
  (* always_ready, result = "iso_n"  *) method Bit#(domains) iso_n;
  (* always_ready, result = "rst_n"  *) method Bit#(domains) rst_n;
  (* always_ready, result = "ret_en" *) method Bit#(domains) ret_en;
  (* always_ready, result = "nmi_o"  *) method Bit#(1)       nmi_o;
  (* always_ready, always_enabled, prefix = "" *)
  method Action pwr_ack((* port = "pwr_ack" *) Bit#(domains) v);
  (* always_ready, always_enabled, prefix = "" *)
  method Action wake_in((* port = "wake_i"  *) Bit#(8)       v);
  (* always_ready, always_enabled, prefix = "" *)
  method Action nmi_in ((* port = "nmi_i"   *) Bit#(4)       v);
endinterface

interface PmuIfc#(numeric type aw, numeric type dw, numeric type domains);
  interface RegIf#(aw, dw) regs;
  interface PmuPins#(domains) pins;
  (* always_ready *) method Bool irq;
endinterface

module mkPmu#(PmuCfg cfg)(PmuIfc#(aw, dw, domains))
    provisos (Mul#(TDiv#(dw, 8), 8, dw), Add#(_a, 8, aw), Add#(_b, domains, dw),
              Add#(_c, 32, dw), Add#(_d, 16, dw), Add#(_e, 8, dw),
              Add#(_f, 4, dw), Add#(_g, 3, dw), Add#(_h, 1, dw),
              Add#(_i, domains, 16));

  PmuRegsIfc#(aw, dw, domains) r <- mkPmuRegs(PmuRegsCfg {
      retention: cfg.retention, wakeup: cfg.wakeup, lock: cfg.lock });

  Wire#(Bit#(domains)) pwrAckW <- mkBypassWire;
  Wire#(Bit#(8))       wakeW   <- mkBypassWire;
  Wire#(Bit#(4))       nmiW    <- mkBypassWire;

  function module#(Reg#(DomState)) mkDomState(Integer i) =
      mkReg(i == 0 ? DOM_ON : DOM_OFF);
  Vector#(domains, Reg#(DomState)) state <- genWithM(mkDomState);
  Vector#(domains, Reg#(Bit#(8)))  waitCnt <- replicateM(mkReg(0));

  Reg#(Bit#(8)) prevWake = roReg(0);
  if (cfg.wakeup) prevWake <- mkReg(0);

  Reg#(Bool) locked = roReg(False);
  Wire#(Maybe#(Bit#(32))) keyW <- mkDWire(tagged Invalid);
  if (cfg.lock) begin
    locked <- mkReg(False);
    rule drive_lock_sts;
      r.lock_sts_locked_in(pack(locked));
    endrule
    rule track_key;
      if (keyW matches tagged Valid .k)
        locked <= (k != 32'h504D_554B);
    endrule
  end

  Reg#(Bit#(3))  irqRaw     <- mkReg(0);
  Reg#(Bit#(3))  irqClrPend[2] <- mkCReg(2, 0);
  Reg#(Bit#(3))  irqSetPend[2] <- mkCReg(2, 0);
  Wire#(Bit#(3)) irqClrW    <- mkDWire(0);
  Wire#(Bit#(3)) irqSetW    <- mkDWire(0);

  rule mark_irq;
    if (irqClrW != 0) irqClrPend[1] <= irqClrPend[1] | irqClrW;
    if (irqSetW != 0) irqSetPend[1] <= irqSetPend[1] | irqSetW;
  endrule

  Bit#(8) d8 = fromInteger(valueOf(domains));
  rule drive_id;
    r.arch_id_in(32'h0600_000F);
    r.cap_in({ 21'h0, pack(cfg.lock), pack(cfg.wakeup), pack(cfg.retention), d8 });
    r.version_in(32'h0001_0000);
  endrule

  rule step;
    Bit#(domains) req = r.pwr_req;
    Bit#(domains) onBits = 0;
    Bool anyBusy = False;
    Bool seqDoneEv = False;

    Bit#(8) wakeTrig = 0;
    if (cfg.wakeup) begin
      prevWake <= wakeW;
      wakeTrig = (wakeW & ~prevWake) & r.wake_en;
      if (wakeTrig != 0) begin
        r.wake_sts_set(wakeTrig);
        req = req | r.wake_dom;
        r.pwr_req_in(req);
      end
    end

    Bit#(4) nmiTrig = nmiW & r.nmi_sts_nmi_en;
    if (nmiTrig != 0) r.nmi_sts_fault_set(nmiTrig);

    for (Integer i = 0; i < valueOf(domains); i = i + 1) begin
      Bool wantOn = (req[i] == 1);
      Bool wantRet = cfg.retention && (r.ret_en[i] == 1);
      case (state[i])
        DOM_OFF: begin
          if (wantOn) begin
            state[i] <= DOM_PWR_UP;
            waitCnt[i] <= 0;
            anyBusy = True;
          end else if (wantRet) begin
            state[i] <= DOM_RET;
          end
        end
        DOM_RET: begin
          if (wantOn) begin
            state[i] <= DOM_PWR_UP;
            waitCnt[i] <= 0;
            anyBusy = True;
          end else if (!wantRet) begin
            state[i] <= DOM_OFF;
          end
        end
        DOM_PWR_UP: begin
          anyBusy = True;
          Bool ackOk = (r.seq_cfg_ack_en == 0) || (pwrAckW[i] == 1);
          if (waitCnt[i] >= r.seq_cfg_pwr_wait && ackOk) begin
            state[i] <= DOM_ISO_OFF;
            waitCnt[i] <= 0;
          end else if (waitCnt[i] < r.seq_cfg_pwr_wait) begin
            waitCnt[i] <= waitCnt[i] + 1;
          end
        end
        DOM_ISO_OFF: begin
          anyBusy = True;
          if (waitCnt[i] >= r.seq_cfg_iso_wait) begin
            state[i] <= DOM_ON;
            waitCnt[i] <= 0;
            seqDoneEv = True;
          end else begin
            waitCnt[i] <= waitCnt[i] + 1;
          end
        end
        DOM_ON: begin
          onBits[i] = 1;
          if (!wantOn) begin
            state[i] <= DOM_RST_DN;
            waitCnt[i] <= 0;
            anyBusy = True;
          end
        end
        DOM_RST_DN: begin
          anyBusy = True;
          if (waitCnt[i] >= r.seq_cfg_iso_wait) begin
            state[i] <= DOM_ISO_ON;
            waitCnt[i] <= 0;
          end else begin
            waitCnt[i] <= waitCnt[i] + 1;
          end
        end
        DOM_ISO_ON: begin
          anyBusy = True;
          if (wantRet) begin
            state[i] <= DOM_RET;
            waitCnt[i] <= 0;
            seqDoneEv = True;
          end else if (waitCnt[i] >= r.seq_cfg_pwr_wait) begin
            state[i] <= DOM_PWR_DN;
            waitCnt[i] <= 0;
          end else begin
            waitCnt[i] <= waitCnt[i] + 1;
          end
        end
        DOM_PWR_DN: begin
          anyBusy = True;
          Bool ackLow = (r.seq_cfg_ack_en == 0) || (pwrAckW[i] == 0);
          if (ackLow) begin
            state[i] <= DOM_OFF;
            waitCnt[i] <= 0;
            seqDoneEv = True;
          end
        end
      endcase
    end

    r.pwr_sts_pwr_on_in(zeroExtend(onBits));
    r.pwr_sts_busy_in(pack(anyBusy));

    Bit#(3) hwEv = { pack(nmiTrig != 0), pack(wakeTrig != 0), pack(seqDoneEv) };
    Bit#(3) nextIrq = (irqRaw & ~irqClrPend[0]) | irqSetPend[0] | hwEv;
    irqRaw <= nextIrq;
    irqClrPend[0] <= 0;
    irqSetPend[0] <= 0;
    r.irq_raw_in(nextIrq);
    r.irq_sts_in(nextIrq & r.irq_en);
  endrule

  function Bool isProtected(Bit#(8) a) =
      (a == 8'h00 || a == 8'h08 || a == 8'h0C || a == 8'h10 || a == 8'h18);

  interface RegIf regs;
    method ActionValue#(RegRsp#(dw)) access(RegReq#(aw, dw) req);
      Bit#(8) a = truncate(req.addr);
      if (cfg.lock && req.write && a == 8'h34) begin
        keyW <= tagged Valid truncate(req.wdata);
        return RegRsp { rdata: 0, err: False };
      end else if (cfg.lock && locked && req.write && isProtected(a)) begin
        return RegRsp { rdata: 0, err: False };
      end else begin
        if (req.write && a == 8'h2C) irqClrW <= truncate(req.wdata);
        if (req.write && a == 8'h30) irqSetW <= truncate(req.wdata);
        let rsp <- r.regs.access(req);
        return rsp;
      end
    endmethod
  endinterface

  interface PmuPins pins;
    method Bit#(domains) pwr_en;
      Bit#(domains) o = 0;
      for (Integer i = 0; i < valueOf(domains); i = i + 1)
        if (state[i] != DOM_OFF) o[i] = 1;
      return o;
    endmethod
    method Bit#(domains) iso_n;
      Bit#(domains) o = 0;
      for (Integer i = 0; i < valueOf(domains); i = i + 1)
        if (state[i] == DOM_ISO_OFF || state[i] == DOM_ON || state[i] == DOM_RST_DN) o[i] = 1;
      return o;
    endmethod
    method Bit#(domains) rst_n;
      Bit#(domains) o = 0;
      for (Integer i = 0; i < valueOf(domains); i = i + 1)
        if (state[i] == DOM_ON) o[i] = 1;
      return o;
    endmethod
    method Bit#(domains) ret_en;
      Bit#(domains) o = 0;
      if (cfg.retention)
        for (Integer i = 0; i < valueOf(domains); i = i + 1)
          if (state[i] == DOM_RET) o[i] = 1;
      return o;
    endmethod
    method Bit#(1) nmi_o = pack(r.nmi_sts_fault != 0);
    method Action pwr_ack(Bit#(domains) v); pwrAckW._write(v); endmethod
    method Action wake_in(Bit#(8) v); wakeW._write(v); endmethod
    method Action nmi_in(Bit#(4) v); nmiW._write(v); endmethod
  endinterface

  method Bool irq = (irqRaw & r.irq_en) != 0;
endmodule

endpackage
