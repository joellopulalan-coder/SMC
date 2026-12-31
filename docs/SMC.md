# SMC keys

These keys were found on a **MacBook Pro 14" M5 Max (Mac17,7), macOS 27.2**, which exposes 3,866 SMC keys. Other Macs differ — that's why [hardware reports](../.github/ISSUE_TEMPLATE/hardware_report.yml) are so valuable. You can list the keys on your own Mac with `smcfan keys` (all) or `smcfan keys F` (fans only).

Key names are four characters. Below, `0` and `1` are the fan index and `*` means "any character".

## Fans

| Key | Type | Meaning | Example |
|---|---|---|---|
| `FNum` | ui8 | number of fans | 2 |
| `F0Ac` | flt | actual speed (rpm) | 2315 |
| `F0Tg` | flt | target speed (rpm) — written in manual mode | 2317 |
| `F0Mn` | flt | minimum speed (rpm) | 2317 |
| `F0Mx` | flt | maximum speed (rpm) | 7826 |
| `F0md` | ui8 | mode: 0 = automatic (macOS), 1 = manual; see below for 3 | 0 |
| `F0St` | ui8 | fan status | 5 |
| `F0Dc` | flt | duty cycle (fraction) | 0.09 |

### Other Macs

**None of this has been tested on our own hardware**; it comes from the [reports collected by iSMC](https://github.com/dkorunic/iSMC/tree/HEAD/internal/reports) and from the notes of [other](https://github.com/agoodkind/macos-smc-fan/blob/HEAD/docs/research.md) [projects](https://github.com/exelban/stats). SMC Fan checks which keys exist instead of looking at the model.

- **Mode key**: most M1–M4 Macs call it `F0Md` (capital M), but an M4 Max Mac Studio has `F0md`, like the M5.
- **Mode 3**: with macOS in control, the mode reads 0, or 3 on some M3 and M4 Macs whose fans stand still. Only 1 is manual.
- **`Ftst`** (force test): present on M3 and M4 laptops, which reportedly accept manual mode only after it is set to 1 — and then only after 1 to 15 seconds. Many other Macs, including the M5 Max, don't have the key.
- **Sleep** reportedly resets `Ftst` and hands the fans back to macOS, so SMC Fan checks it every round that a write is refused. If a Mac keeps refusing for 20 seconds, it sets `Ftst` back to 0 and tries again a minute later.
- **Sleeping cores**: `Tp**` and `Tg**` exist on M1–M5, but sensors of cores that are switched off can read 0 or less. They count again as soon as they give a normal reading.
- **MacBook Air**: no `FNum` and no fan keys.

When macOS decides the Mac is cool enough, it stops the fans: `F0Ac` reads 0.

## Temperatures

All temperatures are `flt` in °C. SMC Fan uses the CPU and GPU groups; the others are listed for reference. Readings outside 10–130 °C are ignored.

| Prefix | Count | What it seems to measure | Used by SMC Fan |
|---|---|---|---|
| `Tp**` | 23 | CPU cores (all core types) | ✅ CPU |
| `Tg**` | 84 | GPU | ✅ GPU |
| `Tm**` | ~40 | memory / SoC fabric | |
| `Ts**` | ~15 | SoC | |
| `Te**`, `Tf**` | — | various; `Tf06`/`Tf16` read ~96 °C at idle and are clearly not die temperatures | |
| `TB*T` | 3 | battery | |
| `TC**`, `TH**`, `TN**`, `TV**`, `TW**`, `Ta**` | — | chargers, SSD, NAND, VRMs, wireless, ambient | |

## Power

| Key | Type | Meaning | Example (idle on a 90 W adapter) |
|---|---|---|---|
| `PSTR` | flt | total system power (W) | 19.3 |
| `PDTR` | flt | power coming in from the adapter (W) | 14.3 |
| `PPBR` | flt | battery power (W) | 0.5 |
| `PHPC`, `PHPS` | flt | power rails (W) | 6.4, 5.6 |

Under full CPU + GPU load the M5 Max drew ~100 W from a 90 W adapter, with the battery covering the rest.

## Battery (IORegistry, not SMC)

Battery data comes from the `AppleSmartBattery` IORegistry entry, read with `IORegistryEntryCreateCFProperty`:

| Property | Meaning |
|---|---|
| `Voltage` | battery voltage (mV) |
| `InstantAmperage` | current (mA, signed 64-bit; negative while discharging — `ioreg` prints it as a huge unsigned number) |
| `CurrentCapacity` | charge percentage on Apple Silicon |
| `IsCharging`, `ExternalConnected` | flags |
| `AdapterDetails.Watts` | adapter rating (W) |

Battery power is `Voltage × InstantAmperage / 1,000,000` W. The current is averaged by the battery gauge and lags a few seconds behind the actual load.

## Contributing a key dump

Run these on your Mac and attach the output to a hardware report:

```bash
sysctl -n hw.model machdep.cpu.brand_string
```
```bash
/Library/PrivilegedHelperTools/smcfand keys F
```
```bash
/Library/PrivilegedHelperTools/smcfand keys P | head -40
```

(Use `build/smcfan` instead if you built from source and haven't installed the service.)
