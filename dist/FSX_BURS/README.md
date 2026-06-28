# FSX Steam Edition Ballistic Upset Recovery System

This package installs an invisible XML gauge for the default FSX Steam Edition:

- Cessna 172 Skyhawk (`SimObjects\Airplanes\C172`)
- Beechcraft Bonanza A36 (`SimObjects\Airplanes\Beech_Bonanza_A36`)
- Maule M7 260C Orion (`SimObjects\Airplanes\Maule_M7_260C`)

## Behavior

The gauge continuously monitors aircraft telemetry and arms below 1000 ft AGL
using FSX radio height. While armed, it triggers when:

- absolute bank angle is greater than 80 degrees;
- absolute roll rate is at least 40 degrees per second; and
- roll rate is in the same direction as the current bank.

When triggered, BURS simulates wingtip and tail reaction-control thrusters for
about 1 second:

- wingtip response commands roll opposite the bank direction to level the wings;
- tail response commands nose-down pitch, representing the tail-up thruster;
- the firing latch prevents repeated pulses until the upset condition clears.

## Important FSX implementation note

FSX XML gauges can read the needed telemetry and send simulator key/control
events, but they cannot inject physical torque directly into the flight model.
The requested 450 lb-ft thrusters are represented by a calibrated axis pulse:

- `450 lb-ft` wingtip/tail thruster constant in the gauge;
- mapped to `12287` on FSX's `-16383..+16383` control-axis event range;
- sent through `AXIS_AILERONS_SET` and `AXIS_ELEVATOR_SET` for ~1 second.

If you need mathematically exact external moments, this would need to become a
compiled SimConnect or native gauge module rather than a drop-in XML gauge.

## Install

1. Back up the target aircraft folders if you have other panel mods.
2. Copy this package into the FSX Steam Edition root folder, for example:
   `C:\Program Files (x86)\Steam\steamapps\common\FSX`.
3. Run `install-burs.bat`.
   - If FSX is under `Program Files`, run it as Administrator.
   - You can also run:
     `powershell -ExecutionPolicy Bypass -File install-burs.ps1 -FsxRoot "C:\Path\To\FSX"`.
4. Restart FSX or reload the aircraft.

The installer copies `Gauges\BURS\BURS.xml` into each target aircraft's `panel`
folder and appends an invisible gauge entry to `panel.cfg`. Before modifying a
panel file, it creates a timestamped backup next to it.

## Uninstall

Run `uninstall-burs.bat` from the same package location, or run:

```powershell
powershell -ExecutionPolicy Bypass -File uninstall-burs.ps1 -FsxRoot "C:\Path\To\FSX"
```

The uninstaller removes the BURS panel entry and copied `panel\BURS` folder. It
also backs up each edited `panel.cfg` before removing the entry.

## Manual panel.cfg entry

If you do not want to use the installer:

1. Copy `Gauges\BURS` into the target aircraft's `panel` folder.
2. Add this line to the first `[VcockpitNN]` section in `panel.cfg` using the
   next available contiguous gauge number:

```ini
// Ballistic Upset Recovery System invisible logic gauge
gaugeNN=BURS!BURS, 0,0,1,1
```

Replace `NN` with the next available number, such as `gauge42`.

## Tuning

Edit `Gauges\BURS\BURS.xml` after installation:

- `BURS_AXIS_FROM_450LBFT`: axis command that represents a 450 lb-ft thruster.
  If the roll response is backwards in your FSX control setup, change this from
  `12287` to `-12287`.
- `BURS_TAIL_AXIS_CMD`: elevator axis command for the tail-up/nose-down pulse.
  If your FSX control direction is inverted, change this from `-12287` to
  `12287`.
- `BURS_FIRE_DURATION_SEC`: firing duration, default `1.0`.
- Trigger thresholds are in the `BURS_TRIGGER_CONDITION` block:
  - `1000` ft AGL
  - `80` degrees bank
  - `40` degrees/sec roll rate

This add-on is intended for simulator experimentation only.
