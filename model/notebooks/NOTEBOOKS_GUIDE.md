# DermaLens Notebooks Guide

This document explains the purpose, training/evaluation scope, execution order, and verified outputs of every Jupyter/Colab notebook in `model/notebooks/`.

All new results in this branch use the exact same deterministic, lesion/patient-grouped split (`seed = 42`):
* **Train:** `20,539` images (`ISIC2019: 10,704`, `HAM10000: 6,881`, `PAD_UFES_20: 1,584`, `Fitzpatrick17k: 1,370`)
* **Validation:** `4,489` images (used exclusively for checkpoint selection, ensemble blend tuning, temperature scaling, and 96%-sensitivity threshold fitting)
* **In-Domain Test:** `4,362` images (`4,068` HAM/ISIC/PAD + `294` clean Fitzpatrick17k)
* **Held-Out External Fairness Benchmark:** Stanford **DDI** (`656` images: `171` malignant / `485` benign; expert-labelled Fitzpatrick skin tones `I–II`, `III–IV`, `V–VI`; never seen during training or threshold calibration)

---

## System Architecture (Two-Tier Design)

DermaLens is structured as a **two-tier system**:
1. **Tier 1 — On-Device Mobile App (`M1` / `v1+fitz`):** `MobileNetV3-Large + FairnessAttention + GeM` (`5.16M` params, `0.28` GMACs/view, `~5.51 MB` dynamic-range INT8 TFLite, offline Flutter inference).
2. **Tier 2 — Server Accuracy Ceiling (`M6` Ensemble):** `0.25 · EffNetV2-S (M3) + 0.75 · ConvNeXt-Small (M5)` at `384 × 384` with `8×` TTA (`71.27M` params, `34.02` GMACs/view, `272.2` GMACs for `8×` TTA; `~74.9 MB` INT8 *estimated* — **not** mobile-exportable under 6 MB).

---

## Notebook-by-Notebook Breakdown

### 1. `dermalens_train.ipynb` — Original Local Baseline (`M0` / Legacy v0)
* **Purpose:** Original local GPU (RTX 2050/3050) training and audit notebook for the legacy `MobileNetV3-Large` model (`FairDermNet` v0, pre-Fitzpatrick17k) shipped in the initial Flutter prototype (`dermalens_flutter/assets/fairdermnet_int8.tflite`).
* **What it does:**
  * Loads `master_dataset.csv` and `fairdermnet_rebuilt_splits.csv` (8-class taxonomy: `MEL, BCC, SCC, AK, NV, BKL, DF, VASC`; malignant = `{0,1,2,3}`).
  * Trains `MobileNetV3-Large + FairnessAttention + GeM` at `224 × 224` (`AdamW lr=5e-5`, `CosineAnnealingWarmRestarts`, `α=1.0, β=0.15, γ=0.50`, `focal_gamma=2.0`, `label_smoothing=0.10`).
  * Runs test evaluation, DDI fairness evaluation, threshold calibration, Grad-CAM++, and ONNX/TFLite export.
* **Key Role:** Historical baseline (`M0`) that motivated the fairness audit (DDI AUC `0.585`, FST V–VI AUC `0.484` before adding Fitzpatrick17k and fixing tone supervision).

---

### 2. `dermalens_v1_retrain_colab.ipynb` — Tier-1 On-Device Model (`M1` / `v1+fitz`)
* **Purpose:** Retrains the exact mobile-deployable `MobileNetV3-Large + FairnessAttention + GeM` architecture (`5.16M` params, `224 × 224`) on the full 4-dataset split including **clean Fitzpatrick17k** and corrected skin-tone supervision (`fixed_v1` recipe).
* **Recipe:** `30` epochs max (early-stopped ep 25, best ep `15`), `AdamW(lr=3e-4, wd=1e-2)`, `CosineAnnealingLR`, `α=1.0, β=0.10, γ=0.15`, `focal_gamma=1.5`, `label_smoothing=0.05`, damped inverse-frequency class weights, no EMA, no Mixup/CutMix.
* **Key Verified Outputs (`8×` TTA, `n = 4,362` test / `656` DDI):**
  * **In-domain test:** Acc `73.66%`, BalAcc `63.76%`, Malignant AUC `0.9251`, Val-calibrated threshold `0.1012` (Sens `95.41%`, Spec `64.87%`).
  * **Held-out DDI:** Overall AUC `0.6665` (+0.082 over legacy `M0`), FST I–II `0.6445`, FST III–IV `0.7620`, FST V–VI `0.5595`.
* **Artifacts Saved:** `model/trained_models/m1_v1_fitz17k_mobilenetv3_224/` (`best.pth`, `fairdermnet.onnx`, `training_history.json`, `labels.txt`, `threshold_config.json`).

---

### 3. `dermalens_colab_train.ipynb` — Tier-2 Server Models (`M3`, `M5`, and Ensemble `M6`)
* **Purpose:** Trains the high-resolution (`384 × 384`) Tier-2 accuracy-ceiling backbones and fits the validation-tuned ensemble blend + clinical operating threshold on Colab A100/L4.
* **Models Trained (`v3` recipe: `22` epochs, `EMA=0.995`, `WD=3e-2`, `LS=0.08`, `CutMix(0.8) + Mixup(0.4)`, `α=1.0, β=0.10, γ=0.15`, `focal_gamma=1.5`, `seed=42`):**
  * **`M3` (`effnetv2s_384`):** `tf_efficientnetv2_s.in21k_ft_in1k` (`bb_lr=1e-4, hd_lr=6e-4, drop_path=0.30`, best ep `13`) → Test Acc `78.91%`, BalAcc `74.98%`, Mal AUC `0.9497`, DDI AUC `0.7243`.
  * **`M5` (`convnext_small_384`):** `convnext_small.fb_in22k_ft_in1k_384` (`bb_lr=7.5e-5, hd_lr=5e-4, drop_path=0.35`, best ep `18`) → Test Acc `79.39%`, BalAcc `75.76%`, Mal AUC `0.9517`, DDI AUC `0.7538` (FST V–VI `0.7596`).
  * **`M6` (Ensemble `0.25·M3 + 0.75·M5`, `8×` TTA):** Raw Test Acc `80.17%`, BalAcc `76.32%`, Mal AUC `0.9569`; Val-calibrated threshold `0.2600`; Held-out DDI AUC `0.7605` (FST I–II `0.6902`, III–IV `0.8357`, **V–VI `0.7547`**).
* **Artifacts Saved:** `model/trained_models/m3_v3_effnetv2s_384/`, `model/trained_models/m5_v3_convnext_small_384/`, and `model/trained_models/m6_v3_ensemble_config/`.

---

### 4. `dermalens_full_paper_suite_colab.ipynb` — Complete Publication Benchmark & Audit Suite (Blocks 1–7)
* **Purpose:** Executes the full 7-block IEEE publication evaluation suite on the exact `4,362`-test and `656`-DDI splits, generating publication CSVs and 300-DPI figures under `model/paper_results/`.
* **What Each Block Produces:**
  * **Block 1 (Cells A1–A7):** `1,000×` bootstrap CIs (`test_ci.csv`), malignant triage operating points (`test_triage.csv`), per-tone breakdown (`test_per_tone.csv`, ITA-estimated tones — exploratory only), per-dataset & modality-matched CIs (`per_dataset_modality_ci.csv`), temperature calibration (`calibration_metrics.csv`, ECE `0.0784 → 0.0255`), normalized confusion matrices, and per-class ROC/PR curves (`per_class_roc_pr.csv`).
  * **Block 2 (Cells B1–B5):** Held-out DDI per-group bootstrap CIs (`ddi_report.csv`), `10,000×` permutation tests on TPR & FPR gaps (`ddi_gap_significance.csv`), matched-90%-sensitivity specificity comparison (`ddi_matched_sens90.csv`), DDI ROC & bar charts, and DDI/Fitz17k pHash duplicate check (`phash_duplicate_check.csv`).
  * **Block 3 (Cells C1–C2):** Trains `M4` (`ConvNeXt-S @ 224`) and `M7` (`ResNet50 plain @ 224`) and benchmarks all 7 models `M1`–`M7` (`model_comparison.csv`).
  * **Block 4 (Cells D1–D2):** Trains `X2`–`X6` ablations (`ablation.csv`) plus single-vs-ensemble / `1×`-vs-`8×` TTA / raw-vs-temp-cal ablation (`ensemble_ablation.csv`).
  * **Block 5 (Cells E1–E2):** Trains multi-seed runs (`s1, s2` for `M3` & `M5`, `seeds.csv`) and paired McNemar tests (`mcnemar_tests.csv`).
  * **Block 6 (Cells F1–F3):** Grad-CAM++ visualizations on predicted classes across skin tones, quantitative deletion/insertion AUC & Otsu lesion-mask overlap on `n = 200` images (`explainability_quant.csv`), and top-20 confident error + `NV → MEL` failure analysis (`top20_confident_errors.csv`, `nv_to_mel_by_tone.csv`).
  * **Block 7 (Cells G1–G2):** Deployment latency/size table (`latency.csv`) and initial provenance table (`training_provenance.csv`).

---

### 5. `dermalens_reviewer_fixes_n1_n8_colab.ipynb` — Final Reviewer Audit Patch (Blocks 8 & 9: Cells N1–N8 + P1–P8)
* **Purpose:** Standalone, L4/G4-optimized notebook (`LEGACY_PROFILE = True` for exact FP16 + `bs=32×2` trainer parity with cached models) resolving every IEEE-reviewer critique without overwriting Blocks 1–7.
* **Block 8 (Cells N1–N8):**
  * **N1 (`ckpt_provenance.csv`, `training_provenance_v2.csv`):** Reads actual checkpoint headers & history JSONs, corrects `M1`'s recipe, removes the erroneous `"mobile-exportable"` label from `M3`, and documents the two-tier system.
  * **N2 (`ablation_v2.csv`):** Retrains `X1_full` with the **exact same `train_experiment` recipe** as `X2`–`X6`, uses fresh cache prefix `ABL_X1`, relabels confounded ablations (`X3: No FairnessAttention + beta=0`, `X5: Plain CE — no weights/focal/LS`), and reports dual thresholds (`@0.50` & `@cal`) with permutation `p`-values. (`X1` is the only variant with zero statistically significant TPR or FPR gaps at either threshold and the highest FST V–VI AUC `0.6823`.)
  * **N3 (`seeds_v2.csv`, `seeds_v2_summary_mean_std.csv`):** Retrains `M3_s42` and `M5_s42` with the exact same `train_experiment` recipe as `s1`/`s2` for a valid uniform-recipe `mean ± std` (`M6`: Acc `0.7985 ± 0.0040`, BalAcc `0.7490 ± 0.0027`, AUC `0.9550 ± 0.0007`, DDI AUC `0.7359 ± 0.0048`).
  * **N4 (`phash_test_vs_train.csv`, `phash_dedup_eval.csv`):** GPU-accelerated 64-bit DCT pHash audit across the full `4,362` test split vs `train` and `train+val` (`HAM10000`, `ISIC2019`, `PAD_UFES_20`, `Fitzpatrick17k`) plus deduplicated test metrics.
  * **N5 (`model_comparison_dual.csv`, `v1_vs_new_paired_tests.csv`):** Dual-threshold (`@0.50` & `@cal`) comparison across `M1`–`M7` with `5,000×` permutation `p`-values, per-FST DDI AUCs, benign-DDI AK-spuriousness diagnostics, and paired bootstrap ΔAUC + McNemar tests (`M1 → M2/M3/M5/M6`).
  * **N6 (`latency_v2.csv`):** Measures `M1` PyTorch/ONNX size, distinguishes measured `5.51 MB` TFLite (Tier 1) from *estimated* (`params × 1.05`) server INT8 sizes (Tier 2).
  * **N7:** Live sample inference demos (4 test images + 2 DDI FST V–VI images comparing Tier-1 `M1` vs Tier-2 `M6`).
  * **N8 (`run_manifest.json`):** Logs environment versions, GPU, thresholds, blend weights, and CI/p-value paper guardrails.
* **Block 9 (Cells P1–P8):**
  * **P1 (`gmacs_fixed.csv`):** Fixes ConvNeXt 4D-Linear MAC undercounting via `fvcore` (`M1: 0.28`, `M3: 8.44`, `M5: 25.58`, `M6: 34.02` GMACs/view; `272.2` GMACs for `8×` TTA).
  * **P2 (`triage_ci.csv`):** `1,000×` bootstrap 95% CIs on `sens`, `spec`, `PPV`, and `NPV` at each model's val-calibrated threshold.
  * **P3 (`calibration_definitions.csv`):** Separates **temperature scaling** (`T = 0.683`: ECE `0.0784 → 0.0255`, Acc `80.17%` and BalAcc `76.32%` **unchanged**) from **val-fitted prior multipliers** (Acc `80.42%`, BalAcc `74.62%`).
  * **P4 (`resolution_clean.csv`, `resolution_clean_mcnemar.csv`):** Clean same-recipe `224` vs `384` control (`M3_224_s42` vs `M3_s42`: `p = 0.0055`; `M5_224_s42` vs `M5_s42`: `p = 0.129`).
  * **P5 (`ddi_auc_paired.csv`):** Paired `2,000×` bootstrap ΔAUC confirming `M6` significantly improves overall DDI AUC over `M1` (`+0.094 [0.051, 0.136]`) and FST V–VI AUC (`+0.195 [0.110, 0.281]`).
  * **P6 (`gradcam_chance_baseline.csv`):** Computes exact chance-level Otsu lesion-mask area (`0.2932 ± 0.1829`) on the same 200 images vs observed Grad-CAM++ overlap (`0.3360 ± 0.1844`, `1.15×` enrichment).
  * **P7 (`paper_tables.md`):** Auto-generates all publication Markdown tables and asserts headline `M6` consistency (`BalAcc = 0.7632`, `AUC = 0.9569`).
  * **P8 (`ckpt_fingerprints.json`):** Records SHA-256 fingerprints (`first 50 MB`) for all 11 checkpoints and refreshes the frozen results archive.

---

## Recommended Execution Order (Full Reproduction)

1. `dermalens_v1_retrain_colab.ipynb` → produces Tier-1 `M1 (v1+fitz)` checkpoint & eval cache.
2. `dermalens_colab_train.ipynb` → produces Tier-2 `M3`, `M5`, and Ensemble `M6` checkpoints & eval caches.
3. `dermalens_full_paper_suite_colab.ipynb` → produces Blocks 1–7 benchmark results, `M4`/`M7`, `X2`–`X6`, `s1`/`s2`, Grad-CAM++, and 300-DPI figures.
4. `dermalens_reviewer_fixes_n1_n8_colab.ipynb` → produces final verified `N1`–`N8` & `P1`–`P8` tables, `paper_tables.md`, `run_manifest.json`, and `ckpt_fingerprints.json`.

*(Note: All four Colab notebooks in this folder already contain their full executed outputs saved inline, and all generated CSVs, JSONs, Markdown tables, and 300-DPI figures are archived under `model/paper_results/`.)*
