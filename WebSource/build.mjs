import { build } from "esbuild";
import { cp, mkdir, readFile, readdir, rm, writeFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

const sourceRoot = path.dirname(fileURLToPath(import.meta.url));
const outputRoot = path.resolve(sourceRoot, "../Sources/mdReader/Resources/Web");
const expectedSuffix = path.join("Sources", "mdReader", "Resources", "Web");

if (!outputRoot.endsWith(expectedSuffix)) {
  throw new Error(`Refusing to replace unexpected output directory: ${outputRoot}`);
}

await rm(outputRoot, { force: true, recursive: true });
await mkdir(outputRoot, { recursive: true });

await Promise.all([
  build({
    entryPoints: [path.join(sourceRoot, "src/renderer.js")],
    outfile: path.join(outputRoot, "renderer.bundle.js"),
    bundle: true,
    define: { "process.env.NODE_ENV": JSON.stringify("production") },
    format: "iife",
    legalComments: "none",
    minify: true,
    platform: "browser",
    target: ["safari17"],
  }),
  build({
    entryPoints: [path.join(sourceRoot, "src/styles.css")],
    outfile: path.join(outputRoot, "styles.css"),
    assetNames: "fonts/[name]",
    bundle: true,
    legalComments: "none",
    loader: {
      ".ttf": "file",
      ".woff": "file",
      ".woff2": "file",
    },
    minify: true,
    target: ["safari17"],
  }),
]);

await cp(path.join(sourceRoot, "src/index.html"), path.join(outputRoot, "index.html"));

function licenseFileName(fileName) {
  return /^(licen[cs]e|copying|notice)(\..+)?$/i.test(fileName);
}

const lock = JSON.parse(await readFile(path.join(sourceRoot, "package-lock.json"), "utf8"));
const packages = [];
const seen = new Set();

for (const [packagePath, metadata] of Object.entries(lock.packages)) {
  if (!packagePath.startsWith("node_modules/") || metadata.dev === true) continue;

  const directory = path.join(sourceRoot, packagePath);
  let packageJSON;
  try {
    packageJSON = JSON.parse(await readFile(path.join(directory, "package.json"), "utf8"));
  } catch {
    continue;
  }

  const identity = `${packageJSON.name}@${packageJSON.version}`;
  if (seen.has(identity)) continue;
  seen.add(identity);

  const files = await readdir(directory);
  const licenseName = files.find(licenseFileName);
  const licenseText = licenseName
    ? (await readFile(path.join(directory, licenseName), "utf8")).trim()
    : "License text is not included in the published package; see the package source URL.";

  packages.push({
    homepage: packageJSON.homepage ?? packageJSON.repository?.url ?? "",
    license: packageJSON.license ?? metadata.license ?? "Unspecified",
    licenseText,
    name: packageJSON.name,
    version: packageJSON.version,
  });
}

packages.sort((left, right) => left.name.localeCompare(right.name) || left.version.localeCompare(right.version));

const notices = [
  "THIRD-PARTY SOFTWARE NOTICES",
  "",
  "mdReader's offline renderer includes the runtime packages listed below.",
  "The notices and license texts are reproduced from the installed npm packages.",
  "",
];

for (const dependency of packages) {
  notices.push("=".repeat(78));
  notices.push(`${dependency.name} ${dependency.version}`);
  notices.push(`License: ${dependency.license}`);
  if (dependency.homepage) notices.push(`Source: ${dependency.homepage}`);
  notices.push("-".repeat(78));
  notices.push(dependency.licenseText);
  notices.push("");
}

await writeFile(path.join(outputRoot, "THIRD_PARTY_NOTICES.txt"), notices.join("\n"));

console.log(`Built offline renderer in ${outputRoot}`);
console.log(`Included notices for ${packages.length} runtime packages`);
