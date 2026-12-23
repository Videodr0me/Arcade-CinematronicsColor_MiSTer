# Cinematronics Color for MiSTer FPGA

| Boxing Bugs | War of the Worlds (color) |
| --- | --- |
| [![A red boxing glove extends past the breached cyan octagonal wall as a bomb bursts in bright orange rays, surrounded by green bugs, a yellow flying bug and round bombs.](screenshots/boxing-bugs.png)](screenshots/boxing-bugs.png) | [![Two green Martian tripods with purple eyes fire white-hot heat rays past the player's shielded yellow gunner, who fires red shots upward beneath a descending green saucer.](screenshots/war-of-the-worlds-color.png)](screenshots/war-of-the-worlds-color.png) |

**Boxing Bugs** (Cinematronics, 1981) puts a spring-loaded boxing glove on the
back of a cannon. Bugs push ticking bombs toward the eight walls around
you. Catch a bomb off-center with a shot and it rolls away at an angle.
The glove reaches over bombs to punch the bugs behind them. Punch a flying
bug and it drifts away seeing stars. Punch it again for another 400 points.
Boxing Bugs also features music, cartoon intermissions and an unusual bonus
round. After round three, the walls give way to two bug houses. You have
30 seconds to catch the bugs asleep. Aim your shots to send live bombs
rolling like billiard balls through the doors as they open.

**War of the Worlds** (Cinematronics, 1981) is the unreleased color prototype
of the Martian invasion game. Tim Skelly turned the idea of *Space Invaders*
into a view from the ground. A distant speck grows into a tripod striding
toward your gun. The most unnerving detail is the eye. You can watch its purple
light sweep across the walker's face while you slide into position for a shot. When the
heat ray fires, the shield buys you a few moments to get clear.

## Support the Project

Bringing 1981 Cinematronics hardware and an unreleased color prototype back to
life takes months of schematic analysis, analog sound modeling calibrated
against real arcade cabinets, and custom HD vector CRT engineering, all shared
freely for the MiSTer community. If you enjoy playing these games and want to
fuel more hardware-accurate arcade cores, consider dropping a few quarters in
the slot to support Videodr0me's work.

[![Support Videodr0me on Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20A%20Coffee-support-yellow?style=flat-square&logo=buy-me-a-coffee)](https://buymeacoffee.com/Videodr0me)

---

## Original Hardware

Both games share the same core vector platform:

| Subsystem | Shared hardware |
| --- | --- |
| CPU | Cinematronics 12-bit TTL CCPU at 5 MHz (20 MHz crystal divided by four) |
| Work RAM | 256 words of 12-bit RAM |
| Vector timer | 74S288 PROM at E8 (32 x 8 bits) and three cascaded 74LS163 counters at E6, D6 and C6 |
| Color interface | Cinematronics RGB color converter (assembly 81-11517-01 on Boxing Bugs), four bits each for red, green and blue |
| Monitor | Wells-Gardner 6100-series color XY monitor |

Game-specific hardware:

| Subsystem | Boxing Bugs | War of the Worlds (color) |
| --- | --- | --- |
| Program ROM | Eight 4 KiB EPROMs, 32 KiB total | Four 4 KiB EPROMs, 16 KiB total |
| Sound | Cinematronics discrete sound board, assembly **81-11516-01** (schematic 72-11516-00), with programmable music divider, bell and noise generators | Discrete sound board with War of the Worlds control wiring, a drone oscillator, shield tone, gunfire and explosion circuits. The Star Castle manual lists assembly **38-10861-01**, PCB 80-10875-01 and schematic 72-10861-02. |

## Renderer Features

- **Color vectors.** Fully supports the original 4096-color RGB444 color generator across multiple target resolutions: 1080p60, 720p (2x at 1440p, 720p120 and 720p60), 480p (480p120 and 480p60), 480i and 240p.
- **Bloom and halo.** Bloom creates a narrow glow around bright strokes, while halo spreads light across a wider area. Both have independently adjustable brightness curves. Additional controls determine the intensity, spread and compression of the halo.
- **Phosphor trails.** Light from one vector frame can persist into the next. Short, Medium and Long decay change how long a moving glove, gunshot or walker leaves a trace.
- **CRT color and mask.** Use the original RGB colors or approximate the phosphor colors of a Wells-Gardner 6100 on a Rec. 709 display. You can change the channel order, switch to black and white, or adjust the slot mask. The mask rotates with the image.
- **Beam and dwells.** A slow-moving beam can leave a brighter line than a faster-moving one, and strokes that cross build up light. The E8 timer sets how long each vector is drawn; a stationary beam dwells and forms a dot. Dot Scale changes the size of those dots independently of line width.
- **Profiles.** The core provides five effects presets tailored to each game and all four target resolutions, ranging from crisp, understated vector clarity to intense CRT glow, wide halos and lingering phosphor trails. Two editable custom slots let you copy a preset, view and tune every effect and save your settings, while keyboard shortcuts switch profiles during play. [OSD options](#video-options)
- **CRT output and cabinet geometry.** Supports native analog CRT output and Direct Video, with horizontal and vertical offset controls to center the picture. Eight orientations (including TATE and mirrored layouts) and two zoom settings accommodate cabinet monitors and CRT overscan. [Video settings](#recommended-mister-video-settings)

## Controls

Both games support two players taking turns. The tables show the default
MiSTer gamepad assignments. You can change them in MiSTer's input menu.

### Boxing Bugs

[![Boxing Bugs panel showing the central spinner, mirrored Cannon and Glove buttons, red Start/Panic buttons and MiSTer mappings.](controls/boxing-bugs.svg)](controls/boxing-bugs.svg)

Turn the shared spinner to aim. The muzzle points one way and the glove points
the other. On either side of the spinner, the **inner white button punches**
and the **outer white button fires**. The red **1** and **2** buttons start a
game. During play they trigger **Panic**, which pushes bombs and ground bugs
away and briefly freezes a flying bug. You get three panics per game.

| MiSTer input | Boxing Bugs action |
| --- | --- |
| Spinner, Mouse X, Paddle, Analog Stick or Left / Right | Turn the barrel. The glove and the muzzle point in opposite directions. |
| A or Left Mouse | Shoot a fireball to push a bomb or a ground bug. |
| B or Right Mouse | Extend the glove to punch a bug. The glove passes over bombs. |
| Start | Red **1** button. Start a one-player game or use Panic during play. |
| Select | Red **2** button. Start a two-player game or use the second Panic button. |
| R | Insert a coin. |
| L | Pause or resume the game. |

On the second controller, **A** and **B** operate the Cannon and Glove buttons
on the right side of the panel. **Start** and **Select** operate the red **1**
and **2** buttons just as they do on the first controller.

Spinners, paddles, a mouse (X axis for rotation, left button to fire, right
button to punch), D-Pad Left/Right and either analog stick on controller 1 or 2
are all available without switching input sources. Open the **Controls**
OSD menu (shown when Boxing Bugs is loaded) to tune cannon and glove rotation:

| Controls option | What it changes |
| --- | --- |
| Sensitivity | Adjusts the spinner, mouse, paddle, D-Pad and the **L/R Speed** and **Circular** stick modes. You can also adjust `spinner_throttle` in `MiSTer.ini`. |
| Direction | **Normal** or **Reversed** sets the turning direction for the spinner, mouse, paddle, D-Pad and the **L/R Speed** and **Circular** stick modes. In **Directional** mode, **Normal** aims the barrel toward the stick and **Reversed** aims the glove. |
| Analog Stick | **L/R Speed** (default) keeps the cannon turning while you hold the stick left or right. Move it slightly for fine adjustments, push farther for faster turns, and release to stop. **Directional** points the barrel (or glove when reversed) directly toward the stick angle. **Circular** turns the barrel by rolling the stick around its rim. **Off** disables stick control. |

### War of the Worlds (color)

[![War of the Worlds panel showing the two Start buttons, Left, Right, Shield and Fire over the tripod and city artwork, with MiSTer mappings.](controls/war-of-the-worlds.svg)](controls/war-of-the-worlds.svg)

The two Start buttons sit at the far left of the panel, followed by **Left**,
**Right**, **Shield** and **Fire**. Hold **Shield** to protect the gunner as
the Martian heat ray sweeps past. Shield time is limited.

| MiSTer input | War of the Worlds action |
| --- | --- |
| Left / Right | Move the gun across the bottom of the screen. |
| A | Fire at a Martian. |
| B | Raise the shield. |
| Start / Select | Start a one-player or two-player game. |
| R | Insert a coin. |
| L | Pause or resume the game. |

### Operator Settings

Open **DIP Switches** in the MiSTer menu to change the operator settings.
The table shows the default settings for each game.

| Setting | Boxing Bugs | War of the Worlds (color) |
| --- | --- | --- |
| Coinage | 1 coin / 1 credit | 1 coin / 1 credit |
| Lives | 3 cannons (3 or 5) | 3 gunners (3 or 5) |
| Shield Time | N/A | Long (Shortest, Short, Long, Longest) |
| Bonus Life | Extra cannon at 50,000 points (30,000 or 50,000) | N/A |
| Demo Sounds | On | Off (On enables the Martian laser in attract mode) |
| Free Play | Off | Off |
| Service Mode / Test Pattern | Off (monitor and color diagnostics) | Off (alignment frame) |
| Bookkeeping | Off (coin-door cumulative statistics) | N/A |

The Boxing Bugs defaults follow the standard game configuration described in
the operator's manual. War of the Worlds uses the switch positions shown on
the Progressive Game Distributors setup sheet for the monochrome kit. The
option descriptions follow the behavior of the color game ROM.

**Bookkeeping** displays the Boxing Bugs coin-door statistics. These are held
in game RAM and are not saved to the SD card. Entering **Service Mode** clears
the game statistics.

In Boxing Bugs **Service Mode**, **A** and **B** on the second controller
select **Menu** and **White Xhatch**.

## Requirements and Installation

Use a DE10-Nano MiSTer with a **32 MB or larger SDRAM module**. The paths
below start at the root of the MiSTer SD card (`/media/fat/`).

1. Copy the latest release RBF from [releases](releases/) (`Arcade-CineColor_*.rbf`) into `_Arcade/cores/`. To build from source instead, see [Compilation](#compilation).
2. Copy [Boxing Bugs.mra](releases/Boxing%20Bugs.mra) and the [`_alternatives`](releases/_alternatives/) folder from `releases/` into `_Arcade/`, preserving the directory structure.
3. Place the `.zip` ROM set files in `games/mame/`. Each MRA identifies the ROM parts by their MAME 0.244 filenames and checksums.
4. Open **Arcade** in the MiSTer menu. Boxing Bugs is available directly in the main list. The [color prototype of War of the Worlds](releases/_alternatives/_War%20of%20the%20Worlds/War%20of%20the%20Worlds%20%28color%29.mra) is available under **alternatives > War of the Worlds**.

| Arcade entry | ROM archive |
| --- | --- |
| Boxing Bugs | `boxingb.zip` |
| War of the Worlds (color) | `wotwc.zip` or the merged parent `wotw.zip` |

## Recommended MiSTer Video Settings

### HDMI on Modern Displays

Unlike conventional raster arcade games from that era, the original vector
hardware draws directly to an XY CRT with no fixed raster resolution or video
timing. CineColor therefore chooses a render resolution and matching raster
video timing from the `video_mode` set in `MiSTer.ini` at startup. For best
quality on a 1080p or 4K display, use **1080p60**, which a 4K display can
cleanly double in both directions. Place this section near the end of
`MiSTer.ini` for both games.

```ini
[CineColor]
video_mode=8      ; 8 for 1080p, or 0 for 720p
direct_video=0    ; use the HDMI scaler
vsync_adjust=0    ; use 1 or 2 for 120 Hz
hdr=0             ; use 1 for HDR on a compatible display
hdmi_limited=0    ; match the display's RGB range

video_mode_ntsc=
video_mode_pal=

vscale_mode=0
vscale_border=0

vfilter_default=
vfilter_vertical_default=
vfilter_scanlines_default=
shmask_default=
shmask_mode_default=0
```

The filter, mask, scale and NTSC/PAL entries above leave glow, slot mask
simulation, timing and scaling to the CineColor core, since MiSTer's
post-processing and scaler overrides can degrade vector quality. If your
display's overscan clips outer game elements, select **Zoom > Wide** under
**Video Geometry**.

For 480p or 720p at **120 Hz**, set `vsync_adjust=1` or `2` with a compatible
480p or 720p `video_mode` and see the [Service Menu](#service-menu) section
to enable **120 Hz**.

### RetroTINK over HDMI

When using a RetroTINK-4K or another HDMI scaler, set `direct_video=0` and
`video_mode=8` in `[CineColor]`, even if Direct Video is enabled globally.
This allows CineColor to draw the vectors at 1080p and send the full-resolution
image to the scaler automatically. Direct Video defaults to 480i. Upscaling a
lower resolution - even with a RetroTINK - reduces quality compared to letting
the core render vectors at 1080p. Note for expert users: you can also override the
render resolution in the [Service Menu](#service-menu) without setting
`direct_video=0`.

### CRT and Direct Video Output

For a **15 kHz CRT** on the native analog output, the 240-line 15 kHz startup
mode below selects **480i** automatically.

```ini
[CineColor]
video_mode=720,240,60 ; set 720,480,60 for 31 kHz monitors (480p)
direct_video=0
video_mode_ntsc=
video_mode_pal=
vsync_adjust=0
vga_scaler=0
forced_scandoubler=0
```

For a **31 kHz CRT** on the native analog output, change `video_mode` to
`720,480,60` in the snippet above.

For **Direct Video** through an HDMI-to-analog adapter, change
`direct_video` to `1` or `2`. Direct Video defaults to **480i**, which can be
changed to **240p**, **480p** (60 Hz/120 Hz) or higher resolutions in the
[Service Menu](#service-menu).

## Video Options

### Video Profiles & Effects

Each game has five presets tailored to all four rendering resolutions.
Both games include **A Touch of CRT**, **80s Cruise Control** (default),
**80s Overdrive** and **Neon Knockout**. The fifth preset is **A Bug's Eye**
for Boxing Bugs and **A Martian's Eye** for War of the Worlds.

Two additional **Custom** slots let you create your own profiles.

Custom 1 starts with **80s Cruise Control** and Custom 2 with **80s Overdrive**,
using the presets for the current game and resolution. You can copy any profile
into a custom slot (or between custom slots) to view and edit its controls. Use
**Save Settings** in MiSTer to retain your edits for the next launch.
[Profile shortcuts](#profile-shortcuts)

| Custom control | What it changes |
| --- | --- |
| Dot Scale | Enlarges stationary beam dots. Choose 1x, 1.5x, 2x, 2.5x, 3x, 4x or 5x. |
| Brightness | Adjusts the brightness of the vectors and their contribution to bloom, halo and white spill. Choose a value from 8 to 15. |
| Bloom Width / Bloom Curve | Width sets how far the bloom extends on each side of a vector. Curve sets how strongly the bloom reacts to vector brightness. |
| Halo / Halo Curve | Set the amount of the wider glow and how it responds as the source gets brighter. |
| Halo Spread / Halo Compression | Original uses the standard halo spread. Focus concentrates the halo around objects. Wide 1 and Wide 2 spread it farther out. Compression softens the brightest parts of the halo while preserving the fainter glow. |
| Halo Grid | Sets the reach of the halo effect. Use **16x16** for a broader, more diffuse glow, or **8x8** for a tighter, more localized halo. |
| Inter-Frame Decay | Off disables phosphor trails. Short, Medium and Long leave increasingly persistent phosphor trails. |
| Color Space | Original uses the native RGB colors. WG6100->709 approximates the Wells-Gardner 6100 phosphors on a Rec. 709 display. |
| Color Channels | Choose different RGB channel orders and effects for unconventional looks. |
| Slot Mask | Adds a CRT slot mask pattern at Mild, Medium or Max strength. Off removes it. |

### Profile Shortcuts

| Shortcut with the OSD closed | Action |
| --- | --- |
| `-` / `=` (the `+` key) | Previous / next profile. These are the two keys to the right of zero on a US keyboard. |
| `F6` | Copy the current look into Custom 1. |
| `F7` | Copy the current look into Custom 2. |

After copying a look, select the destination slot to view and edit it. Use MiSTer's
**Save Settings** to keep your changes. Once a custom slot is saved, it persists across resolutions, unlike the preset profiles, which adapt to the current resolution.

### Video Geometry

| Option | What it changes |
| --- | --- |
| Orientation | Choose normal, 90 degrees in either direction, 180 degrees, a horizontal or vertical mirror, or a mirror combined with a quarter-turn. |
| Zoom | **Normal** is the standard framing for modern displays, maximizing screen use. **Wide** leaves extra margin around the edges for displays whose overscan would otherwise clip outer game elements (many CRTs). |
| CRT H-Offset / CRT V-Offset | Shown in SD modes (240p, 480i and 480p) to center the picture. Each horizontal step moves it four pixels, up to 12 in either direction; vertical steps depend on the scan format. Both controls default to zero. |

### System

**Pause when OSD is open** (default Off) automatically pauses the game while
you use the menu. Pausing also mutes the game audio.

**Dim video after 60s** (default On) halves the picture brightness after one
minute while paused.

**PCB Audio Filter** (default On) models the final amplifier response of each
sound board. Off selects the preamplifier output.
In **War of the Worlds**, both settings retain the Class-B crossover
distortion that shapes the background drone.

## Service Menu

**Advanced use only:** The **Service Menu** provides wide-ranging diagnostic and video
controls for expert users, but suboptimal settings can reduce
image quality substantially. If unsure, leave all options at their defaults for
normal play (use **Reset Settings**).

Add the `MiSTer.ini` configuration from
[Recommended MiSTer Video Settings](#recommended-mister-video-settings)
regardless of Service Menu settings, and always verify that your display
(especially a CRT) supports the chosen scan rate before changing **Override**
or **120 Hz**.

To enable **120 Hz** on a compatible 480p or 720p setup (with `vsync_adjust=1`
or `2` in `MiSTer.ini`), open **Service Menu** in the OSD and turn **120 Hz**
on. Choose **Keep Resolution (10s)** within 10 seconds to confirm the new
resolution and refresh rate. Otherwise the core restores both previous
settings. Use **Save Settings** to keep confirmed changes.

Typical use cases for the Service Menu are:

- **1280 x 1024 display with Pixel Perfect 1080p:** Set **Override** to
  **1080p** and **Aspect Ratio** to **Pixel Perfect** to display a sharp 1:1
  unscaled 1440 x 1080 render centered in the 1024-line window with only light
  edge cropping (pair with **Zoom > Wide** under **Video Geometry** if needed).
- **2048 x 1536 display with full-screen 1080p:** In **Auto**, CineColor
  pixel-doubles the 720p render to 1920 x 1440 inside the 2048 x 1536 frame.
  Setting **Override** to **1080p** (leaving **Aspect Ratio** on **Auto**, or
  selecting **Scale 4:3**; both produce the same 4:3 scaling here) fills the
  2048 x 1536 screen from the 1440 x 1080 render.

If your display loses sync or stays black, close the OSD and try one of these
recovery options:

- **15 kHz rescue:** Hold **`F3`** or **Coin + Glove/Shield** (default `R + B`).
  After 3 seconds the core selects **480i** for this session. Keep holding to
  reach **240p** at 6 seconds. Scaled HDMI uses MiSTer's configured video mode.
- **Reacquire display size:** Hold **`F4`** for 3 seconds to re-read the active
  HDMI width and height from MiSTer (takes effect only when **Override** is set to **Auto**).

## Compilation

Open the **[CineColor Quartus project](CineColor.qpf)** in **Quartus Prime
Lite 17.0.2** and select **Processing > Start Compilation**. Quartus generates
`output_files/CineColor.rbf`, which supports both games.

The project includes the WG6100 and sound board tables. The optional Python
scripts in [tools/tables](tools/tables/) verify them by default. Use `--write`
to regenerate them.

## Hardware Reference and Verification

CineColor models the CCPU and both sound boards from Cinematronics schematics. The RGB interface follows the interconnect schematic and David Fish's reconstruction of the color converter. We compared pitch, note timing and selected effects with original cabinet and 1981 PCB recordings.

- **Master clock.** H2 divides 20 MHz by four for a 5 MHz CCPU clock and 38.147 Hz refresh. The 20 MHz crystal on the Boxing Bugs schematic differs from MAME's 19.923 MHz. Note intervals measured in an original cabinet recording of the interlude were about 0.4% shorter, consistent with a 20 MHz clock.
- **Vector timing.** `DV` sets `DRAWING` immediately, so `JDR` can branch while F8 counts ten clocks for the DAC to settle. E8 sets the draw time. The CPU schematic shows a direct path from G8 to F10 that MAME does not emulate. Zonn Moore's guide gives an eleven-clock delay.
- **Watchdog.** The CCPU must execute `CST` during `PROCEED`, the final eighth of each frame. The board resets the CPU as soon as it misses that window, a deadline that differs from MAME's three-frame timeout.
- **CCPU bus.** In a run of one-cycle instructions the board adds a wait on every second fetch. `NRM` hangs if A and B are zero, `OUT` can use either accumulator and `DV` preserves both. MAME ignores the board's fetch waits, caps `NRM` at 16 shifts, limits `OUT` to A and overwrites both accumulators on `DV`.
- **Direct stores.** A direct `STA` takes two clocks. J14/F14 add a third only if the opcode is at an odd ROM address immediately after a taken jump or `LKP`. MAME ignores the board's conditional wait and always counts three.
- **Boxing Bugs controls.** `OUT1` holds the spinner count steady across all eight bit reads. The coin-door Bookkeeping switch on P6 is separate from the Service switch on E2 SW7. MAME ignores P6 and reads the counter without the board's hold signal.
- **War of the Worlds options.** The color ROM uses E2 SW1 and SW3 for Shield Time and SW5 for the attract-mode laser sound. CineColor combines the board's two Shield Time switches into one four-way setting, unlike MAME, which lists them separately without identifying their function.
- **Boxing Bugs sound.** CineColor models six LM566 circuits and the U70 output stage. U43 divides by 11, giving a music clock of 113,636 Hz after U33 and U44. Pitches measured in an original cabinet recording imply 113,606 Hz. The divide-by-nine calculation in MAME's default HLE is incorrect and raises pitch by 22.22%.
- **War of the Worlds sound.** The two drone tones produce a 3.393 Hz beat at maximum pitch. Measurements from two original cabinet recordings give about 3.4 Hz. CineColor models both LM566 circuits and the board's IC25 output stage, which MAME does not emulate. The drone retains Q17/Q18 crossover distortion.

[CCPU timing](docs/schematics/ccpu_e8_prom_timer.txt) | [RGB and controls](docs/schematics/color_converter_81-11517-01.txt) | [Boxing Bugs sound](docs/schematics/boxing_bugs_sound_72-11516-00.txt) | [War of the Worlds sound](docs/schematics/wotw_sound_72-10861-02.txt)

## Credits and Acknowledgments

- **Cinematronics** designed the original arcade hardware. **Scott Boden** began *Outpost*, which **Jack Ritter** developed into Boxing Bugs.
- **Rob Patton** proposed the Martian walkers for War of the Worlds, and **Tim Skelly** drew their three-legged walk cycle. The color game ROM also credits **Scott Boden**. [Interviews with the original developers](https://allincolorforaquarter.blogspot.com/2013/01/the-ultimate-so-far-history-of.html)
- **Videodr0me** implemented the CCPU, RGB interface and discrete sound boards for MiSTer using original Cinematronics schematics and cabinet recordings. He also developed the sparse vector framebuffer and HD vector video effects pipeline, including bloom, halo, phosphor decay, color-space mapping and the CRT slot mask.
- The CCPU and RGB interface are based on original schematics, **Zonn Moore**'s [CCPU Programmer's Reference Guide](https://www.outerworldarcade.com/cinematronics/manuals/Cinematronics_CPU_Programmers_Reference.pdf), **David Fish**'s [RGB color converter schematic](https://arcarc.xmission.com/Web%20Archives/ionpool.net%20%28Dec-31-2020%29/arcade/Converter_Schematic.pdf) and **Aaron Giles**' [CCPU implementation for MAME](https://github.com/mamedev/mame/blob/master/src/devices/cpu/ccpu/ccpu.cpp).
- Special thanks to **Alexey Melnikov (Sorgelig)** and the **MiSTer community** for developing and maintaining the [MiSTer FPGA platform](https://github.com/MiSTer-devel/Main_MiSTer).

## License

The core is distributed under the GNU General Public License, version 3.
Individual components retain the license notices in their source files.
[License](LICENSE) and [Changelog](CHANGELOG.md)
