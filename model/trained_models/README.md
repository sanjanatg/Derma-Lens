# Trained DermaLens Models (Git LFS)

This directory stores the final trained model weights (tracked via **Git LFS** in `.gitattributes`), export metadata, and training histories for the two-tier DermaLens system.

## Included Production Checkpoints

| Folder | Model ID | Tier | Architecture & Input | File(s) | SHA-256 (`first 50 MB`) | Test Acc / BalAcc / AUC (`n=4,362`) | Held-Out DDI AUC (`n=656`) |
|---|---|---|---|---|---|---:|---:|
| `m1_v1_fitz17k_mobilenetv3_224/` | **M1 (`v1+fitz`)** | Tier 1 (Mobile App) | `MobileNetV3-Large + FA + GeM @ 224` (`5.16M`) | `best.pth` (`20.8 MB`), `fairdermnet.onnx` (`20.7 MB`), `fairdermnet_int8.tflite` (`5.53 MB`, NHWC, 96% top-1 / 99% binary parity), `tflite_parity_report.json`, `labels.txt`, `threshold_config.json`, `training_history.json` | `77191c6a1f009202` | `73.66%` / `63.76%` / `0.9251` | `0.6665` (V–VI: `0.5595`) |
| `m2_v2_effnetv2s_224/` | **M2** | Tier 2 (`224` ctrl) | `EffNetV2-S + FA @ 224` (`21.29M`) | `best.pth` (`86.0 MB`), `labels.txt`, `threshold_config.json`, `training_history.json` | `674436b2e6c0efcb` | `76.27%` / `71.10%` / `0.9413` | `0.7188` (V–VI: `0.6546`) |
| `m3_v3_effnetv2s_384/` | **M3** | Tier 2 (Server) | `EffNetV2-S + FA @ 384` (`21.29M`) | `best_effnetv2s_384.pth` (`86.1 MB`), `history_effnetv2s_384.json` | `f83d92ab08da6773` | `78.91%` / `74.98%` / `0.9497` | `0.7243` (V–VI: `0.6908`) |
| `m5_v3_convnext_small_384/` | **M5** | Tier 2 (Server) | `ConvNeXt-Small + FA @ 384` (`49.98M`) | `best_convnext_small_384.pth` (`200.1 MB`), `history_convnext_small_384.json` | `16fac3ffba0ed2c2` | `79.39%` / `75.76%` / `0.9517` | `0.7538` (V–VI: `0.7596`) |
| `m6_v3_ensemble_config/` | **M6** | Tier 2 (Ceiling) | `0.25 · M3 + 0.75 · M5 @ 384` (`71.27M`, `8×` TTA) | `labels.txt`, `threshold_config.json` (`th = 0.2600`) | *(uses `M3` + `M5`)* | **`80.17%`** / **`76.32%`** / **`0.9569`** | **`0.7605`** (V–VI: **`0.7547`**) |

## Auxiliary Benchmark / Ablation / Seed Checkpoints (Archived on Google Drive)
To keep the repository within GitHub's free 1 GB Git LFS quota, intermediate ablation (`X1_full`, `X2`–`X6`), resolution-control (`M4`, `M3_224_s42`, `M5_224_s42`), plain-baseline (`M7`), and multi-seed (`M3_s42/s1/s2`, `M5_s42/s1/s2`) checkpoints are archived on Google Drive (`MyDrive/DermaLens/paper_results/checkpoints/`). Their SHA-256 fingerprints are recorded in `model/paper_results/results/ckpt_fingerprints.json`, and all their verified evaluation tables are committed under `model/paper_results/results/`.

## Cloning With Model Weights
```bash
git lfs install
git clone -b models-and-paper-suite https://github.com/sanjanatg/Derma-Lens.git
```
