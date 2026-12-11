# Comparing the Meta graphics presets on Rift S

Use this short test to find the sharpest setting that stays smooth on your PC. It covers the **direct Meta edition of [beta 2](https://github.com/WiseSoundDaryl/harley-supermodel-vr/releases/tag/v0.1.0-beta.2)**. The Rift S runs at **80 Hz**, giving the game **12.5 ms per refresh**. Balanced is the 75% setting used in the original Rift S playtest.

## Set up once

1. Extract beta 2 to a fresh folder and put your own complete Export Revision B ZIP in `ROMs`. Either `harley.zip` or `harleyb.zip` works. Using a fresh folder gives this test its own save slot.
2. Open Meta Horizon Link with the Rift S and Touch controllers connected. Leave SteamVR closed. Keep your Meta resolution setting, headset position and PC settings the same throughout. Open **HarleyVR-Meta.exe**, choose **Balanced** with the right stick, and press **A**.
3. Choose a rider and automatic transmission. Once the riding view appears, stop at a readable sign with the bike upright and press **F5** in the game window to save this spot. Use **F7** to return to it for each pass. If you prefer to choose presets on the monitor, open **HarleyVR.exe → Meta graphics on this PC**.

## Four short passes

Run **Balanced → Quality → Performance → Balanced**. Each percentage scales the recommended width and height of each eye. Quit normally between passes (hold both side grips for two seconds), then reopen the launcher. Check that the previous choice is still selected before changing presets.

On every pass, load the saved spot, look at the same sign and note the smallest word you can read. Glance along the same road marking for edge shimmer, then ride the same stretch for **30 seconds**. Note each visible hitch and where it happened. After quitting and before starting the next pass, copy the two `OpenXR eye` lines from the player folder’s `Supermodel.log` to record the actual render sizes.

| Pass | Eye size (left / right) | Smallest readable word / shimmer | Hitches in 30 s |
| --- | --- | --- | --- |
| Balanced · 75% | | | |
| Quality · 100% | | | |
| Performance · 50% | | | |
| Balanced repeat · 75% | | | |

**Optional timing evidence.** If you already use Meta’s Performance HUD, use the same display for every pass. Write down the application FPS and the increase in application and compositor dropped-frame counts over the 30-second ride. Startup frames fall outside that interval. [Meta Performance HUD guide](https://developers.meta.com/horizon/documentation/native/pc/dg-hud/)

Choose Quality if it makes the sign easier to read or reduces shimmer while the ride feels as smooth as both Balanced passes. If the two Balanced passes differ noticeably, repeat the outlier before drawing a conclusion. A report with your GPU, four rows and preferred preset is enough. Stop whenever you feel uncomfortable.
