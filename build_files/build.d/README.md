# Feature build steps

Scripts here (`NN-name.sh`) are sourced by `build.sh` (section 5b), in name order,
after the desktop theme and before the NVIDIA and early-boot steps. Use them for a
feature's packages and settings so it doesn't need to edit `build.sh`:

```bash
# build_files/build.d/20-glow.sh
dnf5 install -y dolphin
```

They run with `set -euo pipefail`, as root, inside the image build. Files a feature
ships go in `system_files/` as usual.
