import torch
import torch.nn as nn
import torch.nn.functional as F


class SiameseJobMatcher(nn.Module):
    """Dual-encoder neural network for semantic Resume-to-JD matching."""

    def __init__(
        self,
        input_dim: int = 256,
        hidden_dim: int = 256,
        emb_dim: int = 128,
        pair_feat_dim: int = 4,
    ) -> None:
        super().__init__()
        self.input_dim = input_dim
        self.hidden_dim = hidden_dim
        self.emb_dim = emb_dim
        self.pair_feat_dim = pair_feat_dim

        self.encoder = nn.Sequential(
            nn.Linear(input_dim, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.GELU(),
            nn.Dropout(0.15),
            nn.Linear(hidden_dim, hidden_dim // 2),
            nn.LayerNorm(hidden_dim // 2),
            nn.GELU(),
            nn.Linear(hidden_dim // 2, emb_dim),
        )
        # Fusion: [neural_cos, l1_dist, *pair_features]
        fusion_in = 2 + pair_feat_dim
        self.head = nn.Sequential(
            nn.Linear(fusion_in, 24),
            nn.GELU(),
            nn.Dropout(0.1),
            nn.Linear(24, 1),
        )

    def encode(self, x: torch.Tensor) -> torch.Tensor:
        z = self.encoder(x)
        return F.normalize(z, p=2, dim=-1)

    def forward(
        self,
        res_vec: torch.Tensor,
        jd_vec: torch.Tensor,
        pair_features: torch.Tensor,
    ) -> torch.Tensor:
        z_res = self.encode(res_vec)
        z_jd = self.encode(jd_vec)
        neural_cos = (z_res * z_jd).sum(dim=-1, keepdim=True)
        l1_dist = (z_res - z_jd).abs().mean(dim=-1, keepdim=True)
        combined = torch.cat([neural_cos, l1_dist, pair_features], dim=-1)
        logits = self.head(combined).squeeze(-1)
        return torch.sigmoid(logits)
