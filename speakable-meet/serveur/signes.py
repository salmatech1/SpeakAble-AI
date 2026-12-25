"""Turns a sign (a short sequence of MediaPipe landmarks) into numbers for the
word classifier and into frames for the avatar.

Used in the same way for training (Kaggle data) and in the server (camera
frames), so that both see exactly the same features.

Coordinates are MediaPipe image coordinates (x right, y down, 0 to 1). They are
made independent of the camera: centred between the shoulders, divided by the
shoulder width, and mirrored so that the most active hand is always "dom"
(left-handed signers become comparable to right-handed ones).
"""
import numpy as np

POSE_IDX = [0, 11, 12, 13, 14, 15, 16]  # nose, shoulders, elbows, wrists (MediaPipe pose)
NOSE, L_SH, R_SH = 0, 1, 2              # positions inside POSE_IDX
T = 20                                   # every sign is resampled to 20 frames


def assign_hands(hands, pose):
    """hands: list (per frame) of lists of (21, 3) arrays, in any order.
    Returns two (F, 21, 3) arrays with NaN when missing: slot 0 is the hand on
    the left of the image, slot 1 the one on the right. With one hand, the side
    is decided by the middle of the shoulders."""
    frames = len(hands)
    out = np.full((frames, 2, 21, 3), np.nan, dtype=np.float32)
    for f, found in enumerate(hands):
        found = [h for h in found if h is not None and not np.isnan(h).all()]
        if not found:
            continue
        found.sort(key=lambda h: h[0, 0])
        if len(found) >= 2:
            out[f, 0], out[f, 1] = found[0], found[-1]
        else:
            middle = np.nanmean(pose[f, [L_SH, R_SH], 0]) if not np.isnan(pose[f, [L_SH, R_SH], 0]).all() else 0.5
            out[f, 0 if found[0][0, 0] < middle else 1] = found[0]
    return out


def normalize(hands2, pose):
    """hands2: (F, 2, 21, 3), pose: (F, 7, 3). Returns (dom, sub, pose), all
    centred on the shoulders, scaled by the shoulder width and mirrored so that
    the dominant hand is "dom"."""
    shoulders = pose[:, [L_SH, R_SH], :2]
    if np.isnan(shoulders).all():
        centre = np.array([0.5, 0.5], dtype=np.float32)
        width = 0.3
    else:
        centre = np.nanmean(shoulders.reshape(-1, 2), axis=0)
        width = float(np.nanmean(np.linalg.norm(shoulders[:, 0] - shoulders[:, 1], axis=1)))
        if not np.isfinite(width) or width < 1e-3:
            width = 0.3
    scale = np.array([width, width, width], dtype=np.float32)
    offset = np.array([centre[0], centre[1], 0.0], dtype=np.float32)
    hands = (hands2 - offset) / scale
    body = (pose - offset) / scale

    # The dominant hand moves and appears the most.
    def activity(slot):
        present = ~np.isnan(hands[:, slot, 0, 0])
        if present.sum() < 2:
            return float(present.sum())
        wrists = hands[present, slot, 0, :2]
        return float(present.sum()) + 5.0 * float(np.abs(np.diff(wrists, axis=0)).sum())

    if activity(0) > activity(1):
        hands = hands[:, ::-1].copy()
        hands[..., 0] *= -1
        body = body.copy()
        body[..., 0] *= -1
        body[:, [L_SH, R_SH]] = body[:, [R_SH, L_SH]]
        body[:, [3, 4]] = body[:, [4, 3]]
        body[:, [5, 6]] = body[:, [6, 5]]
    return hands[:, 1], hands[:, 0], body


def _fill(sequence):
    """Fills NaN frames with the nearest known frame; all NaN -> zeros."""
    present = ~np.isnan(sequence.reshape(len(sequence), -1)).any(axis=1)
    if not present.any():
        return np.zeros_like(sequence), present
    index = np.arange(len(sequence))
    known = index[present]
    nearest = known[np.abs(index[:, None] - known[None, :]).argmin(axis=1)]
    return sequence[nearest], present


def _resample(sequence, length=T):
    positions = np.linspace(0, len(sequence) - 1, length)
    low = np.floor(positions).astype(int)
    high = np.minimum(low + 1, len(sequence) - 1)
    weight = (positions - low).reshape(-1, *([1] * (sequence.ndim - 1)))
    return sequence[low] * (1 - weight) + sequence[high] * weight


def features(hands, pose):
    """hands: list per frame of detected hands (each (21, 3)); pose: (F, 7, 3).
    Returns a 1-D float32 vector, or None when no hand was seen."""
    pose = np.asarray(pose, dtype=np.float32)
    hands2 = assign_hands(hands, pose)
    seen = ~np.isnan(hands2[:, :, 0, 0]).all(axis=1)
    if seen.sum() == 0:
        return None
    first, last = np.argmax(seen), len(seen) - np.argmax(seen[::-1])
    dom, sub, body = normalize(hands2[first:last], pose[first:last])
    parts = []
    for hand in (dom, sub):
        filled, present = _fill(hand)
        wrist = filled[:, :1]
        size = np.linalg.norm(filled[:, 9, :2] - filled[:, 0, :2], axis=1).reshape(-1, 1, 1)
        shape = (filled - wrist) / np.maximum(size, 1e-3)
        parts += [_resample(filled[..., :2]).reshape(T, -1),
                  _resample(shape[..., :2]).reshape(T, -1),
                  _resample(present.astype(np.float32).reshape(-1, 1))]
    body_filled, _ = _fill(body)
    parts.append(_resample(body_filled[..., :2]).reshape(T, -1))
    vector = np.concatenate(parts, axis=1).reshape(-1)
    return np.nan_to_num(vector).astype(np.float32)


def avatar_frames(hands, pose, max_frames=60, fps=30):
    """Normalized frames for the avatar: ({"fps", "frames"}) where each frame is
    {"pose", "dom", "sub"} with lists of [x, y, z] (y down), None for a
    missing hand. Long signs keep one frame out of two (fps adjusted)."""
    pose = np.asarray(pose, dtype=np.float32)
    hands2 = assign_hands(hands, pose)
    seen = ~np.isnan(hands2[:, :, 0, 0]).all(axis=1)
    if seen.sum() == 0:
        return {"fps": fps, "frames": []}
    first, last = np.argmax(seen), len(seen) - np.argmax(seen[::-1])
    dom, sub, body = normalize(hands2[first:last], pose[first:last])
    step = max(1, int(np.ceil(len(dom) / max_frames)))
    body, _ = _fill(body)

    def points(array):
        if np.isnan(array).any():
            return None
        return np.round(array.astype(float), 3).tolist()

    frames = [{"pose": np.round(body[f].astype(float), 3).tolist(), "dom": points(dom[f]), "sub": points(sub[f])}
              for f in range(0, len(dom), step)]
    return {"fps": round(fps / step, 2), "frames": frames}


# ---------- Classifier stored as plain numbers (no pickle) ----------
# A scikit-learn model saved with joblib only loads with the same scikit-learn
# version. The deployed model is exported as arrays and run with numpy, so the
# server works whatever the versions on the computer.

def predict_proba(model, vector):
    x = (vector - model["mean"]) / model["scale"]
    if model["kind"] == "mlp":
        layers = int(model["layers"])
        for i in range(layers):
            x = x @ model[f"W{i}"] + model[f"b{i}"]
            if i < layers - 1:
                x = np.maximum(x, 0)
    else:  # logistic regression
        x = x @ model["W0"] + model["b0"]
    x = x - x.max()
    p = np.exp(x)
    return p / p.sum()
