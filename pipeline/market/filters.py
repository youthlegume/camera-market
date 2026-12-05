"""Decide which Yahoo results are a working camera body of a given model."""
from __future__ import annotations

import re
import unicodedata

FILM, DIGITAL = 23640, 2084261633
NOT_BODY_CATS = {23684, 23720, 2084052265, 2084313032, 23664}  # lenses, accessories, manuals, catalogs, film
NOT_BODY_CAT_WORDS = ("バッテリー", "充電器", "ケース", "ストラップ", "アクセサリー", "レンズ")

# "for the T2": a case, strap, hood, back, manual made for the camera, not the camera.
ACCESSORY = re.compile(
    r"(用|専用|対応)\s*(の)?\s*(革|本革|レザー)?\s*(ケース|ストラップ|フード|キャップ|フィルター|バッテリー|充電器|"
    r"裏蓋|データバック|デートバック|説明書|取説|ソフトケース|ハードケース|グリップ|ファインダー|シャッターボタン)"
)
NOT_A_CAMERA = re.compile(
    r"カタログ|パンフレット|チラシ|書籍|ムック|雑誌|写真集|"
    r"(説明書|取説|箱|元箱|空箱|ケース|ストラップ|レンズ|フード|キャップ|裏蓋)のみ|"
    r"まとめ|計\s*\d+\s*点|\d+\s*台\s*(セット|まとめ)|ジャンク品?\s*まとめ"
)
# A title naming a part (a back, finder, lens, winder) is that part unless it also says body, kit or "with".
PART_WORDS = re.compile(
    r"フィルムバック|バック|マガジン|ホルダー|ファインダー|プリズム|レンズ|lens|グリップ|ワインダー|モータードライブ|"
    r"フラッシュ|ストロボ|スピードライト|ケース|ストラップ|フード|フィルター|アダプター|A12|A24|120/220|"
    r"スクリーン|バッテリー|充電器|互換|シール|保護フィルム|back|holder|finder|grip|battery|charger", re.I
)
# "80mm F2.8", "f=90mm", "1:2.4": a lens. Alone, without body or kit, the listing is the lens.
LENS_SPEC = re.compile(r"\d+\s*mm\s*/?\s*f\s*/?\s*\d|f\s*=\s*\d+\s*mm|\b1\s*:\s*\d(\.\d)?\b", re.I)
STRONG_BODY = re.compile(r"ボディ|ボデー|本体|body|セット|キット|kit|付", re.I)
BODY_CUES = re.compile(
    r"ボディ|ボデー|本体|body|カメラ|camera|一式|セット|付|キット|kit|レンジファインダー|一眼レフ|コンパクト|"
    r"フィルムカメラ|デジタルカメラ|中判|動作品|完動品|美品", re.I
)
FOR_PARTS = re.compile(r"ジャンク|部品取り|現状品|不動|動作未確認|難あり|訳あり")


def norm(text: str) -> str:
    """Full-width letters and digits to ASCII so 'Ｔ２' matches 'T2'."""
    return unicodedata.normalize("NFKC", text or "")


def is_body(item: dict, model: dict) -> bool:
    cats = set(item.get("cat") or [])
    if cats & NOT_BODY_CATS:
        return False
    if model["cat"] not in cats:  # film PEN F vs digital PEN-F, lenses filed under other trees
        return False
    if any(w in (item.get("catName") or "") for w in NOT_BODY_CAT_WORDS):
        return False
    title = norm(item.get("title", ""))
    if ACCESSORY.search(title) or NOT_A_CAMERA.search(title):
        return False
    if PART_WORDS.search(title) and not BODY_CUES.search(title):
        return False
    if model["cat"] == FILM and LENS_SPEC.search(title) and not STRONG_BODY.search(title) and model["type"] in (
            "SLR", "Medium format", "Rangefinder"):
        return False
    low = title.lower()
    if not any(norm(w).lower() in low for w in model["inc"]):
        return False
    if any(norm(w).lower() in low for w in model["exc"]):
        return False
    if any(re.search(r, title, re.I) for r in model.get("exc_re", [])):
        return False  # a sibling model that shares the name, like the GA645Zi under the GA645
    return True


def for_parts(item: dict) -> bool:
    return bool(FOR_PARTS.search(norm(item.get("title", ""))))


GRADES = {
    "NEW": "Mint", "USED10": "Mint", "USED20": "Excellent",
    "USED40": "Good", "USED60": "Fair", "USED80": "Poor",
}


def grade(item: dict) -> str:
    return GRADES.get(item.get("itemCondition") or "", "Good")
