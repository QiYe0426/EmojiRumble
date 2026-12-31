// Run after Godot's Windows Desktop export. Copy release docs and licenses
// into dist/ so build output stays purely generated and safely disposable.
import { copyFileSync, mkdirSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { join } from "node:path";

const project = fileURLToPath(new URL("../", import.meta.url));
const out = join(project, "dist");
mkdirSync(out, { recursive: true });

const files = [
  [join(project, "docs", "怎么玩.txt"), join(out, "怎么玩.txt")],
  [join(project, "docs", "角色数据.html"), join(out, "角色数据.html")],
  [join(project, "docs", "licenses", "Godot-LICENSE.txt"), join(out, "Godot-LICENSE.txt")],
  [join(project, "assets", "fonts", "License.txt"), join(out, "Noto-Sans-SC-LICENSE.txt")],
];

for (const [src, dst] of files) {
  copyFileSync(src, dst);
}

console.log("Bundled Windows release docs & licenses into", out);
