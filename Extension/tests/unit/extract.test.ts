// @vitest-environment jsdom
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { beforeEach, describe, expect, it } from "vitest";
import { extract, findReadableRoot, sentenceIndexAt } from "../../src/content/extract";

const fixture = (name: string) => readFileSync(join(__dirname, "..", "e2e", "fixtures", name), "utf8");

function load(html: string) {
  document.documentElement.innerHTML = new DOMParser().parseFromString(html, "text/html").documentElement.innerHTML;
}

describe("findReadableRoot", () => {
  beforeEach(() => load("<body></body>"));

  it("picks the article over navigation, sidebars and footers", () => {
    load(fixture("article.html"));
    const root = findReadableRoot(document);
    expect(root.tagName).toBe("ARTICLE");
  });

  it("finds a content div on pages without semantic markup", () => {
    load(`<body>
      <div class="menu"><a href="/">Home</a> <a href="/a">About</a> <a href="/b">Blog</a></div>
      <div id="story">
        <h2>Story title</h2>
        <p>${"This paragraph has plenty of real words in it. ".repeat(4)}</p>
        <p>${"A second paragraph that is also long enough to count. ".repeat(4)}</p>
      </div>
      <div class="footer">Copyright notice</div>
    </body>`);
    const root = findReadableRoot(document);
    expect(root.id).toBe("story");
  });

  it("falls back to the body for short pages", () => {
    load(`<body><p>Just a short note.</p></body>`);
    expect(findReadableRoot(document).tagName).toBe("BODY");
  });
});

describe("extract", () => {
  it("reads the article body, title first, without page chrome", () => {
    load(fixture("article.html"));
    const result = extract(document, "page")!;
    expect(result.scope).toBe("page");
    const texts = result.sentences.map((s) => s.text);
    expect(texts[0]).toBe("The Quiet Revolution of Reading Aloud");
    expect(texts).toContain("Listening lets people take in long articles while their eyes rest.");
    const all = texts.join(" ");
    expect(all).not.toContain("Subscribe");
    expect(all).not.toContain("Related posts");
    expect(all).not.toContain("console.log");
    expect(all).not.toContain("Hidden text");
    for (const s of result.sentences) expect(result.map.text.slice(s.start, s.end)).toBe(s.text);
  });

  it("reads only the selection when there is one", () => {
    load(fixture("article.html"));
    const p = document.querySelector("#second")!;
    const range = document.createRange();
    range.selectNodeContents(p);
    document.getSelection()!.removeAllRanges();
    document.getSelection()!.addRange(range);
    const result = extract(document, "auto")!;
    expect(result.scope).toBe("selection");
    expect(result.sentences.map((s) => s.text).join(" ")).toBe(p.textContent!.replace(/\s+/g, " ").trim());
    document.getSelection()!.removeAllRanges();
  });

  it("returns null for selection scope without a selection, and for empty pages", () => {
    load(`<body><p>Some text here.</p></body>`);
    document.getSelection()!.removeAllRanges();
    expect(extract(document, "selection")).toBeNull();
    load(`<body><nav>Menu</nav></body>`);
    expect(extract(document, "page")).toBeNull();
  });
});

describe("sentenceIndexAt", () => {
  const sentences = [
    { text: "One.", start: 0, end: 4 },
    { text: "Two.", start: 5, end: 9 },
  ];
  it("finds the containing sentence or the next one", () => {
    expect(sentenceIndexAt(sentences, 2)).toBe(0);
    expect(sentenceIndexAt(sentences, 4)).toBe(1);
    expect(sentenceIndexAt(sentences, 6)).toBe(1);
    expect(sentenceIndexAt(sentences, 20)).toBe(-1);
    expect(sentenceIndexAt(sentences, -1)).toBe(-1);
  });
});
