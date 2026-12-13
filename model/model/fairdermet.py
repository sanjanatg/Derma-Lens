"""
fairdermet.py — FairDermNet: Full Model Architecture (v2)
---------------------------------------------------------
Supports modern ImageNet-21k/1k timm backbones (default:
`tf_efficientnetv2_s.in21k_ft_in1k`) while preserving 100% backward
compatibility with legacy `mobilenetv3_large_100` checkpoints.

v2 Architecture summary (default):
  Input: 224×224×3 RGB (ImageNet normalised; also supports 300×300 / 384×384)
  → EfficientNetV2-S (timm, ImageNet-21k pretrained) → 1280-dim feature map
  → FairnessAttentionModule                          → 1280-dim + fitz_logits [B, 6]
  → Global Average Pooling (quantization-safe ReduceMean; optional GeM)
  → Dropout(0.3) → Linear(1280→256) → BN → ReLU
  → [Risk head]   Dropout(0.2) → Linear(256→num_classes)

Legacy v1 (`mobilenetv3_large_100`) is automatically selected when loading
older checkpoints that lack v2 metadata.
"""

from __future__ import annotations

from pathlib import Path
from typing import Optional, Tuple

import torch
import torch.nn as nn
import torch.nn.functional as F
import torchvision  # Must load before timm to avoid circular import errors

try:
    import timm
    TIMM_AVAILABLE = True
except ImportError:
    TIMM_AVAILABLE = False

from .gem_pooling import GeMPooling
from .fairness_attention import FairnessAttentionModule


# ---------------------------------------------------------------------------
# Utility: load pretrained weights safely
# ---------------------------------------------------------------------------

def _load_backbone(model_name: str, pretrained: bool, **kwargs):
    if not TIMM_AVAILABLE:
        raise ImportError("timm is required. Install with: pip install timm")
    try:
        return timm.create_model(model_name, pretrained=pretrained, **kwargs)
    except Exception as exc:
        if pretrained:
            print(f"[FairDermNet] WARNING: Could not load pretrained weights for "
                  f"{model_name} ({exc}). Initialising from scratch.")
            return timm.create_model(model_name, pretrained=False, **kwargs)
        raise


def _split_mobilenetv3(backbone_full: nn.Module):
    """
    Legacy split for timm MobileNetV3-Large so existing v1 checkpoints load
    with strict=True.
    """
    features = nn.Sequential(
        backbone_full.conv_stem,
        backbone_full.bn1,
        backbone_full.blocks,
    )
    conv_head = backbone_full.conv_head
    bn        = nn.Identity()
    act       = backbone_full.act2
    return features, conv_head, bn, act


class GlobalAvgPool2d(nn.Module):
    """ONNX opset-11 & TFLite quantization-safe global average pooling."""

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        return x.mean(dim=(-2, -1))


# ---------------------------------------------------------------------------
# FairDermNet
# ---------------------------------------------------------------------------

class FairDermNet(nn.Module):
    """
    Fairness-aware CNN for 8-class skin lesion classification.

    Args:
        num_classes (int):       Number of output classes (default 8).
        num_skin_tones (int):    Fitzpatrick classes 0–5 (default 6).
        pretrained (bool):       Load pretrained weights for backbone.
        backbone_name (str):     timm backbone name. Default is
                                 'tf_efficientnetv2_s.in21k_ft_in1k'.
                                 Pass 'mobilenetv3_large_100' for legacy v1.
        use_gem (bool):          Use GeM pooling instead of global avg pool.
                                 Defaults to False for v2 (TFLite-safe) and
                                 True for legacy MobileNetV3 checkpoints.
        gem_p (float):           Initial GeM pooling exponent (when use_gem=True).
        neck_dim (int):          Shared neck projection width (default 256 for v2).
        dropout_backbone (float): Dropout after pooling.
        dropout_head (float):    Dropout inside classification head.
        drop_path_rate (float):  Stochastic depth rate for timm backbone.
        legacy_head (bool):      Use legacy 128->64->8 head (auto-enabled for v1).

    Forward returns:
        Training mode (or return_aux=True) → (risk_logits [B, 8], fitz_logits [B, 6])
        Eval mode                          → risk_logits [B, 8]
    """

    BACKBONE = "tf_efficientnetv2_s.in21k_ft_in1k"
    LEGACY_BACKBONE = "mobilenetv3_large_100"
    BACKBONE_OUT_CHANNELS = 1280

    def __init__(
        self,
        num_classes: int = 8,
        num_skin_tones: int = 6,
        pretrained: bool = True,
        backbone_name: str = BACKBONE,
        use_gem: Optional[bool] = None,
        gem_p: float = 3.0,
        neck_dim: Optional[int] = None,
        dropout_backbone: float = 0.3,
        dropout_head: float = 0.2,
        drop_path_rate: float = 0.2,
        legacy_head: Optional[bool] = None,
        use_fairness_attention: bool = True,
    ):
        super().__init__()

        self.num_classes    = num_classes
        self.num_skin_tones = num_skin_tones
        self.backbone_name  = backbone_name
        self._is_legacy_mnet = (backbone_name == self.LEGACY_BACKBONE)

        if use_gem is None:
            use_gem = self._is_legacy_mnet
        if legacy_head is None:
            legacy_head = self._is_legacy_mnet
        if neck_dim is None:
            neck_dim = 128 if legacy_head else 256

        self.use_gem                = use_gem
        self.neck_dim               = neck_dim
        self.legacy_head            = legacy_head
        self.use_fairness_attention = use_fairness_attention

        # ── Backbone ──────────────────────────────────────────────────────
        if self._is_legacy_mnet:
            backbone_full = _load_backbone(backbone_name, pretrained=pretrained)
            (
                self.backbone_features,
                self.backbone_conv_head,
                self.backbone_bn,
                self.backbone_act,
            ) = _split_mobilenetv3(backbone_full)
            C = 1280
        else:
            extra_kw = {"num_classes": 0, "global_pool": ""}
            if drop_path_rate and drop_path_rate > 0:
                extra_kw["drop_path_rate"] = drop_path_rate
            try:
                self.backbone = _load_backbone(backbone_name, pretrained=pretrained, **extra_kw)
            except TypeError:
                extra_kw.pop("drop_path_rate", None)
                self.backbone = _load_backbone(backbone_name, pretrained=pretrained, **extra_kw)
            C = int(getattr(self.backbone, "num_features", self.BACKBONE_OUT_CHANNELS))

        self.feature_channels = C

        # ── Fairness Attention (optional for B7 ablation) ────────────────
        if use_fairness_attention:
            self.fairness_attention = FairnessAttentionModule(
                in_channels=C,
                num_tones=num_skin_tones,
            )
        else:
            self.fairness_attention = None

        # ── Pooling ───────────────────────────────────────────────────────
        if use_gem:
            self.gem = GeMPooling(p=gem_p, trainable=True)
        else:
            self.gem = GlobalAvgPool2d()

        # ── Neck (shared projection) ──────────────────────────────────────
        self.neck = nn.Sequential(
            nn.Dropout(dropout_backbone),
            nn.Linear(C, neck_dim, bias=False),
            nn.BatchNorm1d(neck_dim),
            nn.ReLU(inplace=True),
        )

        # ── Risk Classification Head ──────────────────────────────────────
        if legacy_head:
            self.risk_head = nn.Sequential(
                nn.Linear(neck_dim, 64, bias=False),
                nn.ReLU(inplace=True),
                nn.Dropout(dropout_head),
                nn.Linear(64, num_classes),
            )
        else:
            self.risk_head = nn.Sequential(
                nn.Dropout(dropout_head),
                nn.Linear(neck_dim, num_classes),
            )

        self._init_weights()

    # -----------------------------------------------------------------------
    def _init_weights(self):
        for m in [self.neck, self.risk_head]:
            for layer in m.modules():
                if isinstance(layer, nn.Linear):
                    nn.init.kaiming_normal_(layer.weight, mode="fan_out",
                                            nonlinearity="relu")
                    if layer.bias is not None:
                        nn.init.zeros_(layer.bias)
                elif isinstance(layer, nn.BatchNorm1d):
                    nn.init.ones_(layer.weight)
                    nn.init.zeros_(layer.bias)

    # -----------------------------------------------------------------------
    def get_param_groups(
        self,
        backbone_lr: float = 1.5e-4,
        head_lr: float = 1e-3,
        weight_decay: float = 1e-2,
    ) -> list[dict]:
        """Return differential LR parameter groups (lower LR for pretrained backbone)."""
        backbone_params = []
        head_params = []
        for name, param in self.named_parameters():
            if not param.requires_grad:
                continue
            if name.startswith("backbone"):
                backbone_params.append(param)
            else:
                head_params.append(param)
        return [
            {"params": backbone_params, "lr": backbone_lr, "weight_decay": weight_decay},
            {"params": head_params,     "lr": head_lr,     "weight_decay": weight_decay},
        ]

    # -----------------------------------------------------------------------
    def extract_features(self, x: torch.Tensor) -> torch.Tensor:
        """
        Run backbone → return spatial feature map [B, C, H, W].
        """
        if self._is_legacy_mnet:
            x = self.backbone_features(x)
            x = self.backbone_conv_head(x)
            x = self.backbone_bn(x)
            x = self.backbone_act(x)
            return x
        feat = self.backbone.forward_features(x)
        # Ensure NCHW layout for vision backbones that might output NHWC
        if feat.ndim == 4 and feat.shape[1] != self.feature_channels and feat.shape[-1] == self.feature_channels:
            feat = feat.permute(0, 3, 1, 2).contiguous()
        return feat

    # -----------------------------------------------------------------------
    def forward(
        self, x: torch.Tensor, return_aux: bool = False
    ) -> Tuple[torch.Tensor, Optional[torch.Tensor]] | torch.Tensor:
        # 1. Backbone
        feat = self.extract_features(x)               # [B, C, H, W]

        # 2. Fairness attention (optional ablation)
        if self.fairness_attention is not None:
            feat_attended, fitz_logits = self.fairness_attention(feat)
        else:
            feat_attended = feat
            fitz_logits = torch.zeros(
                feat.size(0), self.num_skin_tones, device=feat.device, dtype=feat.dtype
            )

        # 3. Spatial pooling
        pooled = self.gem(feat_attended)               # [B, C]

        # 4. Neck projection
        embed = self.neck(pooled)                      # [B, neck_dim]

        # 5. Risk head
        risk_logits = self.risk_head(embed)            # [B, num_classes]

        if self.training or return_aux:
            return risk_logits, fitz_logits
        return risk_logits

    # -----------------------------------------------------------------------
    def predict_proba(self, x: torch.Tensor) -> torch.Tensor:
        """
        Returns softmax probabilities [B, num_classes] in eval mode.
        """
        self.eval()
        with torch.no_grad():
            logits = self(x)
        return F.softmax(logits, dim=-1)

    # -----------------------------------------------------------------------
    def get_gradcam_target_layer(self) -> nn.Module:
        """
        Returns the last spatial conv block — GradCAM++ target.
        """
        if self._is_legacy_mnet:
            children = list(self.backbone_features.children())
            return children[-1]
        if hasattr(self.backbone, "conv_head"):
            return self.backbone.conv_head
        if hasattr(self.backbone, "stages"):
            return self.backbone.stages[-1]
        if hasattr(self.backbone, "blocks"):
            return self.backbone.blocks[-1]
        last_conv = None
        for m in self.backbone.modules():
            if isinstance(m, nn.Conv2d):
                last_conv = m
        return last_conv if last_conv is not None else self.backbone

    # -----------------------------------------------------------------------
    def get_model_config(self) -> dict:
        """Architecture metadata saved inside checkpoints for exact reload."""
        return {
            "backbone_name": self.backbone_name,
            "num_classes": self.num_classes,
            "num_skin_tones": self.num_skin_tones,
            "use_gem": self.use_gem,
            "neck_dim": self.neck_dim,
            "legacy_head": self.legacy_head,
            "use_fairness_attention": self.use_fairness_attention,
        }

    # -----------------------------------------------------------------------
    @classmethod
    def from_checkpoint(cls, ckpt_path: str | Path, **kwargs) -> "FairDermNet":
        path = Path(ckpt_path)
        if not path.exists():
            raise FileNotFoundError(f"Checkpoint not found: {path}")
        raw = torch.load(path, map_location="cpu", weights_only=False)

        if isinstance(raw, dict) and "state_dict" in raw:
            state = raw["state_dict"]
        elif isinstance(raw, dict) and "model_state_dict" in raw:
            state = raw["model_state_dict"]
        else:
            state = raw

        # Strip optional DataParallel / EMA 'module.' prefix
        if any(k.startswith("module.") for k in state.keys()):
            state = {k.replace("module.", "", 1): v for k, v in state.items()}

        # Auto-detect architecture from saved config or state_dict keys
        init_kwargs = dict(kwargs)
        if isinstance(raw, dict) and "model_config" in raw:
            for k, v in raw["model_config"].items():
                init_kwargs.setdefault(k, v)
        elif "backbone_features.0.weight" in state:
            # Legacy v1 MobileNetV3 checkpoint
            init_kwargs.setdefault("backbone_name", cls.LEGACY_BACKBONE)
            init_kwargs.setdefault("use_gem", True)
            init_kwargs.setdefault("legacy_head", True)
            init_kwargs.setdefault("neck_dim", 128)

        model = cls(pretrained=False, **init_kwargs)
        model.load_state_dict(state, strict=True)
        print(f"[FairDermNet] Loaded {model.backbone_name} weights from {path}")
        return model

    # -----------------------------------------------------------------------
    def count_parameters(self) -> dict:
        total     = sum(p.numel() for p in self.parameters())
        trainable = sum(p.numel() for p in self.parameters() if p.requires_grad)
        return {
            "total":       total,
            "trainable":   trainable,
            "total_M":     round(total / 1e6, 2),
            "trainable_M": round(trainable / 1e6, 2),
        }
