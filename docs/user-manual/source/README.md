# Rebuilding the user manual

- `full.sh` + `drive.py`: drive the app on an Android emulator and capture the
  screenshots (start the emulator with `-no-window -gpu swiftshader_indirect`,
  install the release APK first). Crop 5 px from each edge into `img/`.
- `icons.js`: renders the slide icons (needs `react-icons react react-dom sharp`).
- `build.js`: builds `ChemCal-User-Manual.pptx` with `pptxgenjs`; it applies the
  theme with the pptx skill's `apply_theme.js` (path at the top of the file).
  Run with `NODE_PATH` pointing at the folder where `pptxgenjs` is installed.
