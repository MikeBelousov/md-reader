import MarkdownIt from "markdown-it";
import { footnote } from "@mdit/plugin-footnote";
import { katex } from "@mdit/plugin-katex";
import { tasklist } from "@mdit/plugin-tasklist";
import hljs from "highlight.js/lib/common";

function languageName(info) {
  return info.trim().split(/\s+/, 1)[0].toLowerCase();
}

function highlightedCode(source, info) {
  const requestedLanguage = languageName(info);

  if (requestedLanguage && hljs.getLanguage(requestedLanguage)) {
    const result = hljs.highlight(source, {
      language: requestedLanguage,
      ignoreIllegals: true,
    });
    const safeLanguage = requestedLanguage.replace(/[^a-z0-9_-]/g, "");
    return `<pre class="hljs"><code class="language-${safeLanguage}">${result.value}</code></pre>`;
  }

  const result = hljs.highlightAuto(source);
  const detectedClass = result.language
    ? ` class="language-${result.language.replace(/[^a-z0-9_-]/g, "")}"`
    : "";
  return `<pre class="hljs"><code${detectedClass}>${result.value}</code></pre>`;
}

function headingSlug(value) {
  return value
    .normalize("NFKC")
    .trim()
    .toLowerCase()
    .replace(/[^\p{Letter}\p{Number}\s_-]/gu, "")
    .replace(/[\s_]+/g, "-")
    .replace(/-+/g, "-")
    .replace(/^-|-$/g, "");
}

function headingIds(md) {
  md.core.ruler.push("mdreader_heading_ids", (state) => {
    const occurrences = new Map();

    for (let index = 0; index < state.tokens.length - 1; index += 1) {
      const opening = state.tokens[index];
      const inline = state.tokens[index + 1];
      if (opening.type !== "heading_open" || inline.type !== "inline") continue;

      const base = headingSlug(inline.content) || "section";
      const count = occurrences.get(base) ?? 0;
      occurrences.set(base, count + 1);
      opening.attrSet("id", count === 0 ? base : `${base}-${count}`);
    }
  });
}

export function createMarkdownRenderer() {
  const md = new MarkdownIt({
    breaks: false,
    html: false,
    langPrefix: "language-",
    linkify: true,
    typographer: false,
    highlight: highlightedCode,
  });

  md.use(footnote);
  md.use(tasklist, { disabled: true, label: true });
  md.use(katex, {
    throwOnError: false,
    trust: false,
  });
  md.use(headingIds);

  const defaultFence = md.renderer.rules.fence.bind(md.renderer.rules);
  md.renderer.rules.fence = (tokens, index, options, env, renderer) => {
    const token = tokens[index];
    if (languageName(token.info) === "mermaid") {
      return `<pre class="mermaid">${md.utils.escapeHtml(token.content)}</pre>\n`;
    }
    return defaultFence(tokens, index, options, env, renderer);
  };

  return md;
}
