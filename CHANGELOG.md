# Changelog

## Initial Release - 2026-12-23

- **Cinematronics Color (CineColor)** recreates the original Cinematronics
  color vector hardware, including the 12-bit CCPU (72-10626-02 and
  72-11142-02), the E8 PROM vector draw timer and the 12-bit RGB interface
  (81-11517-01). The core supports **Boxing Bugs** and the unreleased
  **War of the Worlds (color)** prototype.
- **HD vector video effects pipeline.** Features velocity-dependent beam
  brightness, adjustable dot size, brightness accumulation, independent
  bloom and halo, four-tap halo smoothing, phosphor trails, automatic white spill,
  WG6100-to-Rec. 709 color conversion and a simulated CRT slot mask.
- **HDMI and CRT output.** Supports 1080p60, 720p120 and 720p60, plus
  480p120, 480p60, 480i and 240p across HDMI, native analog output and
  Direct Video on compatible displays or scalers. **Video Geometry** provides
  eight orientations, two zoom settings and CRT offset controls, while
  advanced video options in the **Service Menu** (resolution override, 120 Hz
  and aspect ratio modes) provide maximum display flexibility.
- **Five video presets and two custom profiles.** Presets are tailored to
  each game and resolution, including **A Bug's Eye** for Boxing Bugs and
  **A Martian's Eye** for War of the Worlds. Keyboard shortcuts cycle
  profiles and copy a favorite into either custom slot.
- **Boxing Bugs sound.** Recreates the discrete sound board
  with six LM566 oscillators, a programmable music divider, paired bells,
  noise generators and the distinctive egg-cracking and high-score sweeps.
- **War of the Worlds sound.** Recreates the discrete sound board
  with LM566 oscillators, the characteristic pulsating drone,
  sweeping laser, star warble, shield, gunfire and explosion effects.
- **PCB audio filtering.** Both sound models were calibrated against
  recordings of original arcade hardware. The selectable PCB Audio Filter
  reproduces each board's final amplifier response and is enabled by
  default.
- **Boxing Bugs controls.** Supports spinner, mouse, paddle, D-Pad and
  three analog-stick modes (L/R Speed, Directional and Circular), with
  adjustable sensitivity and turning direction. Both original Start/Panic
  buttons are supported.
- **War of the Worlds controls.** Recreates the original button layout for
  left and right movement, firing and raising the shield. Separate start
  buttons support one player or two alternating players.
- **Operator settings.** Both games include their original DIP switch
  options for coinage, lives and demo sounds, along with Boxing Bugs'
  separate bookkeeping and service switches and War of the Worlds'
  adjustable shield time and test pattern.

Requires a DE10-Nano MiSTer with at least 32 MB of SDRAM.

**Note for prerelease testers:** If updating from an earlier test build,
select **Reset Settings** in the OSD and save your settings again.
