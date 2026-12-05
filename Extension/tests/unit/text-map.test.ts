// @vitest-environment jsdom
import { beforeEach, describe, expect, it } from "vitest";
import { buildTextMap } from "../../src/content/text-map";

const noSkip = () => false;

describe("buildTextMap", () => {
  beforeEach(() => {
    document.body.innerHTML = "";
  });

  it("collapses whitespace and separates blocks with newlines", () => {
    document.body.innerHTML = `
      <h1>  The   title </h1>
      <p>First <em>emphasised</em>   paragraph.</p>
      <ul><li>One</li><li>Two</li></ul>`;
    const map = buildTextMap(document.body, { skip: noSkip });
    expect(map.text).toBe("The title\nFirst emphasised paragraph.\nOne\nTwo");
  });

  it("treats <br> as a line break", () => {
    document.body.innerHTML = `<p>Line one<br>Line two</p>`;
    expect(buildTextMap(document.body, { skip: noSkip }).text).toBe("Line one\nLine two");
  });

  it("maps flat ranges back to DOM ranges across inline elements", () => {
    document.body.innerHTML = `<p>Hello <b>bold   world</b>, bye.</p>`;
    const map = buildTextMap(document.body, { skip: noSkip });
    expect(map.text).toBe("Hello bold world, bye.");
    const start = map.text.indexOf("bold");
    const range = map.rangeFor(start, start + "bold world".length)!;
    // The collapsed spaces inside <b> are still in the DOM range.
    expect(range.toString()).toBe("bold   world");
    const whole = map.rangeFor(0, map.text.length)!;
    expect(whole.toString()).toBe("Hello bold   world, bye.");
  });

  it("finds the flat index for a DOM position", () => {
    document.body.innerHTML = `<p>Alpha</p><p>  Beta   gamma</p>`;
    const map = buildTextMap(document.body, { skip: noSkip });
    expect(map.text).toBe("Alpha\nBeta gamma");
    const second = document.querySelectorAll("p")[1]!.firstChild!;
    expect(map.indexAt(second, 2)).toBe(map.text.indexOf("Beta"));
    expect(map.indexAt(second, (second as Text).data.indexOf("gamma"))).toBe(map.text.indexOf("gamma"));
    expect(map.indexAt(document.body, 0)).toBe(-1);
  });

  it("leaves out skipped subtrees", () => {
    document.body.innerHTML = `<p>Keep this.</p><nav>Skip menu</nav><p>And this.</p>`;
    const map = buildTextMap(document.body, { skip: (el) => el.tagName === "NAV" });
    expect(map.text).toBe("Keep this.\nAnd this.");
  });

  it("limits to a selection range, clipping partial text nodes", () => {
    document.body.innerHTML = `<p id="a">Before the selection starts here</p><p id="b">and it ends right here, after.</p>`;
    const a = document.getElementById("a")!.firstChild as Text;
    const b = document.getElementById("b")!.firstChild as Text;
    const range = document.createRange();
    range.setStart(a, a.data.indexOf("starts"));
    range.setEnd(b, b.data.indexOf(", after"));
    const map = buildTextMap(document.body, { range, skip: noSkip });
    expect(map.text).toBe("starts here\nand it ends right here");
    expect(map.rangeFor(0, 6)!.toString()).toBe("starts");
  });

  it("does not leave a mapped trailing space before a block break", () => {
    document.body.innerHTML = `<div>Word <span> </span></div><div>Next</div>`;
    const map = buildTextMap(document.body, { skip: noSkip });
    expect(map.text).toBe("Word\nNext");
    for (const seg of map.segments) expect(seg.offsets.length).toBe(seg.flatEnd - seg.flatStart);
  });
});
