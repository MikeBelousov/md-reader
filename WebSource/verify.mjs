import assert from "node:assert/strict";
import { createMarkdownRenderer } from "./src/markdown.js";

const md = createMarkdownRenderer();
const output = md.render(`
# Проверка

<script>alert("unsafe")</script>

| A | B |
| - | - |
| 1 | 2 |

- [x] done

Footnote[^note].

[^note]: text

Inline math: $E = mc^2$

\`\`\`js
const answer = 42;
\`\`\`

\`\`\`mermaid
graph TD
  A["<unsafe>"] --> B
\`\`\`

![relative](./images/example.png)
`);

assert.match(output, /id="проверка"/);
assert.doesNotMatch(output, /<script>/);
assert.match(output, /&lt;script&gt;/);
assert.match(output, /<table>/);
assert.match(output, /type="checkbox"[^>]*checked="checked"[^>]*disabled="disabled"/);
assert.match(output, /class="footnote-ref"/);
assert.match(output, /class="katex"/);
assert.match(output, /class="hljs"/);
assert.match(output, /<pre class="mermaid">[\s\S]*&lt;unsafe&gt;/);
assert.match(output, /src="\.\/images\/example\.png"/);

const unsafeLink = md.render("[unsafe](javascript:alert(1))");
assert.doesNotMatch(unsafeLink, /href="javascript:/);

const duplicateHeadings = md.render("# Same\n\n# Same");
assert.match(duplicateHeadings, /id="same"/);
assert.match(duplicateHeadings, /id="same-1"/);

console.log("Renderer checks passed");
