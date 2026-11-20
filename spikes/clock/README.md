# clock_spike

Step 1 spike: a real macOS app stepped frame by frame on BlaqReel's own clock (`package:blaq_reel/clock.dart`), captured and encoded, with the same pixels every launch.

```bash
flutter build macos --release
tool/proofs.sh     # every proof run and comparison
tool/speed.sh      # the speed table
```

The findings and numbers were written up in `docs/step1/clock.md`, since removed; the repository's history has it.
