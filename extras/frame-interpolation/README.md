# Vulkan 60 FPS Frame Interpolation

This integration renders two shader subframes for every real content frame. The first subframe is motion-compensated between the previous and current game frames, and the second subframe presents the current frame. The interpolation pass runs before the existing CRT chain, so the dither, FSR, phosphor, diffusion and reflection passes remain active.

The Vulkan shader history change in `gfx/drivers_shader/shader_vulkan.cpp` is required. It prevents `OriginalHistory` from advancing on synthetic subframes and advances it only after the final subframe of each real content frame.

Build this RetroArch fork with Vulkan and slang support, replace the target `retroarch.exe`, then run:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\extras\frame-interpolation\install.ps1 -RetroArchDirectory "E:\game\0_RetroArch Sim ui\games\simulators\RetroArch-Win64"
```

The installer backs up `retroarch.cfg` and any existing `config/global.slangp`. It enables Vulkan, 60 Hz VSync, two shader subframes and the combined CRT preset. The interpolation affects only RetroArch because it is rendered inside RetroArch's Vulkan swapchain.

The target is 30 FPS content on a 60 Hz display. Native 60 FPS content should use `video_shader_subframes = "1"` or disable `FI_Enable` to avoid unnecessary duplicate rendering.
