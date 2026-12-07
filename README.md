<div align="center">

<h1>pmu</h1>

<a href="https://github.com/Tape-Out/xrspec"><img alt="spec" src="https://img.shields.io/badge/spec-v0.3-2E3440?style=flat-square"></a>
<img alt="lang" src="https://img.shields.io/badge/lang-BSV-4C6A92?style=flat-square">
<img alt="bus" src="https://img.shields.io/badge/bus-flat-5E81AC?style=flat-square">
<a href="LICENSE-MIT"><img alt="MIT" src="https://img.shields.io/badge/MIT-5E81AC?style=flat-square"></a>
<a href="LICENSE-APACHE"><img alt="Apache-2.0" src="https://img.shields.io/badge/Apache--2.0-6D8CB5?style=flat-square"></a>
<a href="LICENSE-MULAN"><img alt="MulanPSL-2.0" src="https://img.shields.io/badge/MulanPSL--2.0-8FC6D6?style=flat-square"></a>

<sub>Multi-domain power sequencer with isolation, retention, wakeup, NMI fault aggregation and KEY write lock.</sub>

</div>

<hr>

<h3>Configuration</h3>

<div align="center">
<table>
<tr><th align="center" valign="middle"><small>Knob</small></th><th align="center" valign="middle"><small>Default</small></th><th align="center" valign="middle"><small>Type / Domain</small></th><th align="center" valign="middle"><small>Description</small></th></tr>
<tr><td align="center" valign="middle"><small><code>domains</code></small></td><td align="center" valign="middle"><small><code>4</code></small></td><td align="center" valign="middle"><small><code>[1, 16]</code></small></td><td align="center" valign="middle"><small>Parameter domains</small></td></tr>
<tr><td align="center" valign="middle"><small><code>retention</code></small></td><td align="center" valign="middle"><small><code>False</code></small></td><td align="center" valign="middle"><small><code>bool</code></small></td><td align="center" valign="middle"><small>Feature toggle retention</small></td></tr>
<tr><td align="center" valign="middle"><small><code>wakeup</code></small></td><td align="center" valign="middle"><small><code>True</code></small></td><td align="center" valign="middle"><small><code>bool</code></small></td><td align="center" valign="middle"><small>Feature toggle wakeup</small></td></tr>
<tr><td align="center" valign="middle"><small><code>lock</code></small></td><td align="center" valign="middle"><small><code>False</code></small></td><td align="center" valign="middle"><small><code>bool</code></small></td><td align="center" valign="middle"><small>Feature toggle lock</small></td></tr>
</table>
</div>

<details>
<summary><sub>Register Map</sub></summary>

<br />

<div align="center">
<table>
<tr><th align="center" valign="middle"><small>Offset</small></th><th align="center" valign="middle"><small>Register</small></th><th align="center" valign="middle"><small>Description</small></th></tr>
<tr><td align="center" valign="middle"><small><code>0x000</code></small></td><td align="center" valign="middle"><small><code>pwr_req</code></small></td><td align="center" valign="middle"><small>power request per domain (domain 0 resets on)</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x004</code></small></td><td align="center" valign="middle"><small><code>pwr_sts</code></small></td><td align="center" valign="middle"><small>power status and sequencer busy</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x008</code></small></td><td align="center" valign="middle"><small><code>seq_cfg</code></small></td><td align="center" valign="middle"><small>sequencer wait cycles and handshake enable</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x00C</code></small></td><td align="center" valign="middle"><small><code>ret_en</code></small></td><td align="center" valign="middle"><small>retention enable per domain when powered down</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x010</code></small></td><td align="center" valign="middle"><small><code>wake_en</code></small></td><td align="center" valign="middle"><small>wakeup source enable mask</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x014</code></small></td><td align="center" valign="middle"><small><code>wake_sts</code></small></td><td align="center" valign="middle"><small>wakeup source status, write 1 to clear</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x018</code></small></td><td align="center" valign="middle"><small><code>wake_dom</code></small></td><td align="center" valign="middle"><small>domains to wake up on wakeup event</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x01C</code></small></td><td align="center" valign="middle"><small><code>nmi_sts</code></small></td><td align="center" valign="middle"><small>NMI fault status (W1C) and enable mask</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x020</code></small></td><td align="center" valign="middle"><small><code>irq_raw</code></small></td><td align="center" valign="middle"><small>raw interrupt status</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x024</code></small></td><td align="center" valign="middle"><small><code>irq_en</code></small></td><td align="center" valign="middle"><small>interrupt enable mask</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x028</code></small></td><td align="center" valign="middle"><small><code>irq_sts</code></small></td><td align="center" valign="middle"><small>masked interrupt status</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x02C</code></small></td><td align="center" valign="middle"><small><code>irq_clr</code></small></td><td align="center" valign="middle"><small>write 1 to clear interrupt status</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x030</code></small></td><td align="center" valign="middle"><small><code>irq_set</code></small></td><td align="center" valign="middle"><small>write 1 to inject software interrupt</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x034</code></small></td><td align="center" valign="middle"><small><code>key</code></small></td><td align="center" valign="middle"><small>write lock key (0x504D554B unlocks)</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x038</code></small></td><td align="center" valign="middle"><small><code>lock_sts</code></small></td><td align="center" valign="middle"><small>write lock status</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x0F4</code></small></td><td align="center" valign="middle"><small><code>arch_id</code></small></td><td align="center" valign="middle"><small>architecture identifier</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x0F8</code></small></td><td align="center" valign="middle"><small><code>cap</code></small></td><td align="center" valign="middle"><small>hardware capability mask</small></td></tr>
<tr><td align="center" valign="middle"><small><code>0x0FC</code></small></td><td align="center" valign="middle"><small><code>version</code></small></td><td align="center" valign="middle"><small>IP revision identifier</small></td></tr>
</table>
</div>

</details>

<hr>

<h3>Usage</h3>

```console
$ ran lint pmu
$ ran test pmu
$ ran export pmu -f rdl
```

<hr>

<h3>License</h3>

Licensed under [MIT](LICENSE-MIT), [Apache-2.0](LICENSE-APACHE), or [MulanPSL-2.0](LICENSE-MULAN).
