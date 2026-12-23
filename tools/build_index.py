"""Build the compact Vector Macros CLIP index from a local WoW Forever install.

Requires OpenAI CLIP, PyTorch, NumPy and Pillow. Only Data.lua is shipped
with the addon. The checkpoint, original icon artwork and Python are build inputs.
"""
import argparse
import collections
import hashlib
import io
import json
import re
import struct
import time
from pathlib import Path

import clip
import numpy as np
import torch
from PIL import Image

from casc import Casc, Encrypted


ROOT = Path(__file__).resolve().parents[1]
DIMENSIONS = 96
ZERO = 79
MODEL_SHA256 = "40d365715913c9da98579312b702a82c18be219cc2a73407c4526f58eba950af"
CONCEPTS = """
red skull|green skull|blue skull|flaming skull|glowing skull|human skull|skeletal hand|
red shield|blue shield|gold shield|wooden shield|metal shield|round shield|crossed swords|
red sword|blue sword|flaming sword|glowing sword|two swords|two axes|dagger|bow and arrow|
lightning bolt|electric bolt|thunder cloud|storm cloud|blue lightning|purple lightning|
green poison|poison bottle|red potion|blue potion|green potion|purple potion|health potion|
mana potion|healing spell|healing hands|white light|holy light|holy cross|golden cross|
red heart|broken heart|animal paw|paw print|bear paw|cat paw|wolf head|bear head|lion head|
dragon head|dragon eye|demon face|horned demon|blue dragon|red dragon|green dragon|
fire ball|fireball|ball of fire|blue fire|green fire|purple fire|red flame|orange flame|
ice shard|ice crystal|ice block|snowflake|frost bolt|frostbolt|frozen heart|blue crystal|
magic wand|magic circle|magic rune|arcane orb|arcane blast|purple orb|blue orb|green orb|
gold coin|gold pile|treasure chest|wooden chest|key ring|open book|closed book|rolled scroll|
purple flower|red flower|green leaf|four leaf clover|raw meat|cooked meat|piece of bread|
water droplet|water splash|drop of blood|blood drop|broken chain|iron chain|chain link|
black cat|white cat|brown bear|flying bird|bird wings|angel wings|bat wings|spider web|
hour glass|hourglass|sand clock|clock face|target reticle|arrow pointing up|up arrow|down arrow|
speech bubble|musical note|question mark|exclamation mark|check mark|cross mark|stop sign|
wooden hammer|war hammer|pick axe|fishing pole|fishing rod|blacksmith anvil|cooking pot|
camp fire|campfire|yellow star|gold star|blue star|full moon|crescent moon|rising sun|
purple eye|blue eye|red eye|single eye|closed eye|open hand|clenched fist|red fist|
karambit|shuriken|silhouette|sword and shield|sword slash|blood splatter|green smoke|
purple smoke|black smoke|magic portal|swirling vortex|green swirl|swirling flames|
mountain peak|stone wall|stone tower|treasure map|compass rose|horse head|horse shoe|
leather boot|red cape|green cloak|leather glove|plate armor|steel helmet|gold crown|
witch hat|wizard hat|gas mask|human face|elf face|orc face|troll face|dwarf face|
cracked earth|molten lava|toxic gas|poison cloud|radioactive|explosion|shockwave|
death knight|warlock|mage|rogue|paladin|druid|shaman|warrior|priest|hunter|
interrupt|defensive|offensive|taunt|resurrection|dispel|stealth|mount|cooldown|
teleport|healthstone|soulstone|hearthstone|blink|shadowstep|moonfire|sunfire|
berserker|bloodlust|heroism|charge|sprint|shapeshift|travel|flying|swimming
"""


def read_candidates(storage, listfile, extra_ids):
    candidates = {}
    for line in listfile.open(encoding="utf-8-sig"):
        raw_id, separator, path = line.rstrip("\r\n").partition(";")
        if not separator or not raw_id.isdigit():
            continue
        file_id = int(raw_id)
        if file_id not in storage.root:
            continue
        name = path.replace("\\", "/")
        if name.lower().startswith("interface/icons/") and name.lower().endswith(".blp"):
            candidates[file_id] = Path(name).stem
        elif file_id in extra_ids:
            candidates[file_id] = Path(name).stem
    for file_id in extra_ids:
        if file_id in storage.root:
            candidates.setdefault(file_id, str(file_id))
    return sorted(candidates.items())


def decode_blp(data):
    if data[:4] != b"BLP2":
        raise ValueError("not BLP2")
    width, height = struct.unpack_from("<II", data, 12)
    if data[8] == 3:
        offset = struct.unpack_from("<I", data, 20)[0]
        image = Image.frombuffer(
            "RGBA", (width, height), data[offset:offset + width * height * 4],
            "raw", "BGRA", 0, 1,
        )
    else:
        image = Image.open(io.BytesIO(data)).convert("RGBA")
    # Draw onto the dark backdrop used for the preview. Remove the tiny
    # beveled edge found on most square WoW icons before resizing.
    if width == height and width >= 32:
        inset = max(1, int(width * 0.045))
        image = image.crop((inset, inset, width - inset, height - inset))
    background = Image.new("RGB", image.size, (25, 25, 28))
    background.paste(image, mask=image.getchannel("A"))
    return background.resize((224, 224), Image.Resampling.BICUBIC)


def image_embeddings(model, device, storage, candidates, cache, batch):
    if cache.exists():
        existing = np.load(cache, allow_pickle=False)
        if existing["build"].item() == storage.build_name:
            old = {
                int(file_id): feature
                for file_id, feature in zip(existing["ids"], existing["features"])
            }
            print(f"Reusing {len(old):,} cached image embeddings", flush=True)
        else:
            old = {}
    else:
        old = {}
    ids, names, features = [], [], []
    skipped = collections.Counter()
    pending_ids, pending_names, images = [], [], []
    mean = torch.tensor((.48145466, .4578275, .40821073), device=device).reshape(1, 3, 1, 1)
    sd = torch.tensor((.26862954, .26130258, .27577711), device=device).reshape(1, 3, 1, 1)

    def flush():
        if not images:
            return
        tensor = torch.from_numpy(np.stack(images)).to(device)
        tensor = tensor.permute(0, 3, 1, 2).float().div_(255)
        tensor = (tensor - mean) / sd
        with torch.inference_mode():
            embedding = model.encode_image(tensor).float()
            embedding = torch.nn.functional.normalize(embedding, dim=-1)
        ids.extend(pending_ids)
        names.extend(pending_names)
        features.extend(embedding.cpu().numpy())
        pending_ids.clear()
        pending_names.clear()
        images.clear()

    for index, (file_id, name) in enumerate(candidates, 1):
        if file_id in old:
            ids.append(file_id)
            names.append(name)
            features.append(old[file_id])
        elif not storage.has_local(file_id):
            skipped["not downloaded"] += 1
        else:
            try:
                images.append(np.asarray(decode_blp(storage.read_fdid(file_id))))
                pending_ids.append(file_id)
                pending_names.append(name)
            except (Encrypted, KeyError, OSError, ValueError, NotImplementedError, struct.error) as exc:
                skipped[type(exc).__name__] += 1
            if len(images) >= batch:
                flush()
        if index % 1000 == 0:
            print(f"Images {index:,}/{len(candidates):,}; encoded {len(ids):,}", flush=True)
    flush()
    order = np.argsort(ids)
    result = (np.asarray(ids)[order], np.asarray(names)[order], np.asarray(features, dtype=np.float32)[order])
    np.savez(cache, ids=result[0], names=result[1], features=result[2], build=storage.build_name)
    print(f"Embedded {len(ids):,} of {len(candidates):,} candidates; skipped {dict(skipped)}", flush=True)
    return result, dict(skipped)


def name_words(name):
    name = re.sub(r"([a-z])([A-Z])", r"\1 \2", name)
    name = re.sub(r"([A-Z])([A-Z][a-z])", r"\1 \2", name)
    return re.findall(r"[a-z]+", name.lower())


def vocabulary(names, word_file):
    counts = collections.Counter(word for name in names for word in name_words(name))
    words = {word for word, count in counts.items() if len(word) > 2 and count >= 2}
    words.update(word.strip().lower() for word in word_file.read_text(encoding="utf-8").splitlines())
    words.update(term.strip() for term in CONCEPTS.split("|") if term.strip())
    return sorted(word for word in words if re.fullmatch(r"[a-z]+(?: [a-z]+)*", word))


def text_embeddings(model, device, words, batch):
    features = []
    for start in range(0, len(words), batch):
        group = words[start:start + batch]
        prompts = [f"a fantasy game icon depicting {word}." for word in group]
        prompts.extend(f"an illustration of {word}." for word in group)
        with torch.inference_mode():
            vectors = torch.nn.functional.normalize(model.encode_text(clip.tokenize(prompts).to(device)).float(), dim=-1)
            vectors = torch.nn.functional.normalize(vectors[:len(group)] + vectors[len(group):], dim=-1)
        features.extend(vectors.cpu().numpy())
        if start % (batch * 10) == 0:
            print(f"Text {start:,}/{len(words):,}", flush=True)
    return np.asarray(features, dtype=np.float32)


def quantize(values):
    # One scale per principal component gives a compact signed 6-bit
    # representation without sacrificing lower-variance visual detail.
    scale = np.maximum(np.max(np.abs(values), axis=0), 1e-8) / 31
    encoded = np.clip(np.rint(values / scale), -31, 31).astype(np.int8)
    return encoded, scale


def packed_rows(rows):
    return [(row.astype(np.int16) + ZERO).astype(np.uint8).tobytes().decode("ascii") for row in rows]


def write_index(path, ids, names, images, words, texts, build, skipped, candidates):
    mean = images.mean(axis=0)
    centered = images - mean
    covariance = centered.T @ centered
    eigenvalues, axes = np.linalg.eigh(covariance)
    basis = axes[:, -DIMENSIONS:][:, ::-1]
    coordinates = centered @ basis
    queries = texts @ basis
    image_vectors, image_scale = quantize(coordinates)
    text_vectors, text_scale = quantize(queries)
    scales = image_scale * text_scale
    variance = eigenvalues[-DIMENSIONS:].sum() / eigenvalues.sum()
    print(f"Retained visual variance: {variance:.1%}", flush=True)
    icon_lines = "\n".join(
        f"{file_id}\t{name.replace(chr(9), ' ')}\t{vector}"
        for file_id, name, vector in zip(ids, names, packed_rows(image_vectors))
    )
    word_lines = "\n".join(f"{word}\t{vector}" for word, vector in zip(words, packed_rows(text_vectors)))
    # A long bracket Lua literal is printable ASCII with no per-byte escapes.
    # Choose a delimiter that cannot occur inside either packed matrix.
    equals = "="
    while "]" + equals + "]" in icon_lines or "]" + equals + "]" in word_lines:
        equals += "="
    lua_scales = ", ".join(f"{scale:.9g}" for scale in scales)
    header = (
        "-- Generated by tools/build_index.py from OpenAI CLIP ViT-B/32.\n"
        "local _, VM = ...\n"
        "VM.indexData = {\n"
        f"    build = {json.dumps(build)}, model = \"OpenAI CLIP ViT-B/32\",\n"
        f"    dimensions = {DIMENSIONS}, zero = {ZERO}, count = {len(ids)}, words = {len(words)},\n"
        f"    scales = {{ {lua_scales} }},\n"
        f"    icons = [{equals}[\n{icon_lines}]{equals}],\n"
        f"    terms = [{equals}[\n{word_lines}]{equals}],\n"
        "}\n"
    )
    temporary = path.with_suffix(".tmp")
    temporary.write_text(header, encoding="utf-8", newline="\n")
    temporary.replace(path)
    stats = {
        "build": build, "model": "OpenAI CLIP ViT-B/32", "model_sha256": MODEL_SHA256,
        "candidate_count": candidates, "embedded_icons": len(ids), "skipped": skipped,
        "query_terms": len(words), "dimensions": DIMENSIONS, "retained_variance": float(variance),
        "index_bytes": path.stat().st_size,
    }
    path.with_name("index-stats.json").write_text(json.dumps(stats, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(stats, indent=2), flush=True)
    return basis, mean


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--wow", required=True, type=Path)
    parser.add_argument("--listfile", type=Path, default=ROOT / ".build" / "listfile.csv")
    parser.add_argument("--word-file", type=Path, default=ROOT / "tools" / "english-words.txt")
    parser.add_argument("--model", type=Path, default=ROOT / ".build" / "ViT-B-32.pt")
    parser.add_argument("--extra-ids", type=Path, help="optional file containing additional numeric macro icon IDs")
    parser.add_argument("--batch", type=int, default=128)
    parser.add_argument("--limit", type=int)
    parser.add_argument("--output", type=Path, default=ROOT / "Data.lua")
    args = parser.parse_args()
    start = time.monotonic()
    torch.set_num_threads(4)
    extra = set(map(int, re.findall(r"\d+", args.extra_ids.read_text()))) if args.extra_ids else set()
    storage = Casc(args.wow, "wowf")
    candidates = read_candidates(storage, args.listfile, extra)
    print(f"{storage.build_name}: {len(storage.root):,} root files, {len(candidates):,} icon candidates", flush=True)
    if args.limit:
        candidates = candidates[:args.limit]
    device = "cuda" if torch.cuda.is_available() else "cpu"
    print(f"Loading CLIP on {device}", flush=True)
    with args.model.open("rb") as source:
        digest = hashlib.file_digest(source, "sha256").hexdigest()
    if digest != MODEL_SHA256:
        raise ValueError("CLIP checkpoint did not match the expected model SHA-256")
    model, _ = clip.load(str(args.model), device=device)
    model.eval()
    cache = ROOT / ".build" / ("images.npz" if not args.limit else f"images-{args.limit}.npz")
    (ids, names, images), skipped = image_embeddings(model, device, storage, candidates, cache, args.batch)
    if len(ids) < DIMENSIONS:
        raise ValueError("Insufficient decoded images for projection")
    words = vocabulary(names, args.word_file)
    print(f"Encoding {len(words):,} query terms", flush=True)
    texts = text_embeddings(model, device, words, args.batch)
    write_index(args.output, ids, names, images, words, texts, storage.build_name, skipped, len(candidates))
    print(f"Complete in {time.monotonic() - start:.1f}s", flush=True)


if __name__ == "__main__":
    main()
