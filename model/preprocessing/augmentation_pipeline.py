"""
augmentation_pipeline.py — Dermatology-Safe Albumentations Pipeline (v2)
------------------------------------------------------------------------
Designed to preserve diagnostic lesion morphology (ABCDE: Border & Color)
while providing strong geometric invariance and realistic lighting variation:
  1. Single-pass crop/resize (no double-resize blurring)
  2. Full rotation/flip invariance with reflection border padding (no black corners)
  3. Mild photometric jitter that preserves pigment & skin-tone cues
  4. Light random erasing (CoarseDropout) for robustness to hair/occlusions

Two main pipelines:
  - get_train_transforms(): Clean dermatology augmentation for training
  - get_val_transforms():   Minimal (resize + ImageNet normalise — mirrors Flutter)
"""

import cv2
import albumentations as A
from albumentations.pytorch import ToTensorV2

IMAGENET_MEAN = (0.485, 0.456, 0.406)
IMAGENET_STD  = (0.229, 0.224, 0.225)
INPUT_SIZE    = 224


def _make_random_resized_crop(input_size: int):
    """Version-safe RandomResizedCrop across Albumentations 1.x and 2.x."""
    try:
        return A.RandomResizedCrop(
            size=(input_size, input_size),
            scale=(0.75, 1.0),
            ratio=(0.85, 1.15),
            p=1.0,
        )
    except (TypeError, ValueError):
        return A.RandomResizedCrop(
            height=input_size,
            width=input_size,
            scale=(0.75, 1.0),
            ratio=(0.85, 1.15),
            p=1.0,
        )


def _make_coarse_dropout(input_size: int):
    """Version-safe mild CoarseDropout across Albumentations 1.x and 2.x."""
    hole = max(8, input_size // 10)
    try:
        return A.CoarseDropout(
            num_holes_range=(1, 4),
            hole_height_range=(8, hole),
            hole_width_range=(8, hole),
            p=0.25,
        )
    except (TypeError, ValueError):
        return A.CoarseDropout(
            max_holes=4,
            max_height=hole,
            max_width=hole,
            min_holes=1,
            min_height=8,
            min_width=8,
            p=0.25,
        )


def get_train_transforms(input_size: int = INPUT_SIZE) -> A.Compose:
    """
    Dermatology-safe augmentation pipeline for training.

    Improvements over v1:
      - Crops directly from original resolution before resizing (eliminates blur).
      - Uses reflection padding on rotations (eliminates black corner artifacts).
      - Removes ElasticTransform / GridDistortion (preserves lesion border geometry).
      - Uses mild brightness/contrast/HSV shifts (preserves diagnostic pigment
        colors and Fitzpatrick skin-tone signal).
    """
    return A.Compose([
        # ── Spatial (crop on native resolution first) ─────────────────
        _make_random_resized_crop(input_size),
        A.HorizontalFlip(p=0.5),
        A.VerticalFlip(p=0.5),
        A.RandomRotate90(p=0.5),
        A.Affine(
            scale=(0.90, 1.10),
            translate_percent=(-0.05, 0.05),
            rotate=(-180, 180),
            border_mode=cv2.BORDER_REFLECT_101,
            p=0.7,
        ),

        # ── Mild Colour / Lighting Augmentation ───────────────────────
        A.RandomBrightnessContrast(
            brightness_limit=0.15,
            contrast_limit=0.15,
            p=0.5,
        ),
        A.HueSaturationValue(
            hue_shift_limit=5,
            sat_shift_limit=12,
            val_shift_limit=12,
            p=0.3,
        ),

        # ── Mild Focus / Occlusion Robustness ─────────────────────────
        A.GaussianBlur(blur_limit=(3, 3), p=0.1),
        _make_coarse_dropout(input_size),

        # ── Normalise and to Tensor ───────────────────────────────────
        A.Normalize(mean=IMAGENET_MEAN, std=IMAGENET_STD),
        ToTensorV2(),
    ])


def get_val_transforms(input_size: int = INPUT_SIZE) -> A.Compose:
    """
    Minimal validation/test pipeline.
    Only resize + normalise — no stochastic augmentation.
    """
    return A.Compose([
        A.Resize(height=input_size, width=input_size),
        A.Normalize(mean=IMAGENET_MEAN, std=IMAGENET_STD),
        ToTensorV2(),
    ])


def get_tta_transforms(input_size: int = INPUT_SIZE) -> list:
    """
    Test-Time Augmentation (TTA) transforms.
    Returns a list of 8 deterministic pipelines:
      original, h-flip, v-flip, both-flip, +90°, -90°, +90°+hflip, -90°+hflip

    Usage in inference:
        preds = []
        for tta in get_tta_transforms():
            aug = tta(image=img_rgb)['image'].unsqueeze(0)
            preds.append(model(aug))
        final_pred = torch.stack(preds).mean(0)
    """
    base = [
        A.Normalize(mean=IMAGENET_MEAN, std=IMAGENET_STD),
        ToTensorV2(),
    ]

    def _compose(geo_transforms):
        return A.Compose(
            [A.Resize(input_size, input_size)] + geo_transforms + base
        )

    return [
        _compose([]),
        _compose([A.HorizontalFlip(p=1.0)]),
        _compose([A.VerticalFlip(p=1.0)]),
        _compose([A.HorizontalFlip(p=1.0), A.VerticalFlip(p=1.0)]),
        _compose([A.Rotate(limit=(90, 90), p=1.0)]),
        _compose([A.Rotate(limit=(-90, -90), p=1.0)]),
        _compose([A.Rotate(limit=(90, 90), p=1.0), A.HorizontalFlip(p=1.0)]),
        _compose([A.Rotate(limit=(-90, -90), p=1.0), A.HorizontalFlip(p=1.0)]),
    ]
