import mermaid from "mermaid";
import { createMarkdownRenderer } from "./markdown.js";

const content = document.getElementById("content");
const markdown = createMarkdownRenderer();
let renderSequence = 0;

mermaid.initialize({
  deterministicIds: true,
  securityLevel: "strict",
  startOnLoad: false,
  suppressErrorRendering: true,
  theme: window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "default",
});

function renderMermaid(nodes, sequence) {
  if (nodes.length === 0) return;

  queueMicrotask(() => {
    if (sequence !== renderSequence) return;
    void mermaid.run({ nodes, suppressErrors: true }).catch((error) => {
      console.error("Unable to render Mermaid diagram", error);
    });
  });
}

function render(markdownSource, revision) {
  const source = typeof markdownSource === "string" ? markdownSource : String(markdownSource ?? "");
  const fragment = document.createRange().createContextualFragment(markdown.render(source));
  content.replaceChildren(fragment);

  const sequence = ++renderSequence;
  renderMermaid(Array.from(content.querySelectorAll(".mermaid")), sequence);
  return revision;
}

function fragmentTarget(fragment) {
  let id;
  try {
    id = decodeURIComponent(fragment.slice(1));
  } catch {
    id = fragment.slice(1);
  }

  if (!id) return content;
  const targetById = document.getElementById(id);
  if (targetById && content.contains(targetById)) return targetById;

  return Array.from(content.querySelectorAll("[name]")).find(
    (candidate) => candidate.getAttribute("name") === id,
  );
}

content.addEventListener("click", (event) => {
  if (!(event.target instanceof Element)) return;
  const anchor = event.target.closest("a[href]");
  if (!anchor || !content.contains(anchor)) return;

  const href = anchor.getAttribute("href");
  if (!href?.startsWith("#")) return;

  event.preventDefault();
  const target = fragmentTarget(href);
  if (target === content) {
    window.scrollTo({ top: 0, behavior: "smooth" });
  } else {
    target?.scrollIntoView({ block: "start", behavior: "smooth" });
  }
});

Object.defineProperty(window, "mdReader", {
  configurable: false,
  enumerable: true,
  writable: false,
  value: Object.freeze({ render }),
});

document.documentElement.dataset.mdReaderReady = "true";
