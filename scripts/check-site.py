"""Check the self-contained Pages assets and published Practice figures offline."""
import csv
import re
from html.parser import HTMLParser
from pathlib import Path
from statistics import median

ROOT = Path(__file__).resolve().parents[1]
SITE = ROOT / "site"
WEB = "https://nafisfaysal.github.io/OpenSkydive/"


class Page(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = set()
        self.references = set()

    def handle_starttag(self, tag, attrs):
        values = dict(attrs)
        identifier = values.get("id")
        if identifier:
            assert identifier not in self.ids, f"Duplicate ID {identifier}"
            self.ids.add(identifier)
        for key in ("src", "href", "data-dialog"):
            if key in values:
                ref = values[key]
                self.references.add("#" + ref if key == "data-dialog" else ref)
        if values.get("property") == "og:image":
            self.references.add(values["content"])


def timings(name, route, field, runs):
    with (ROOT / "docs" / "benchmarks" / name).open() as source:
        values = [float(row[field]) for row in csv.DictReader(source)
                  if row["path"] == route and int(row["i"]) > 0]
    assert len(values) == runs, f"Unexpected trial count for {route}"
    return median(values)


def main():
    html = (SITE / "index.html").read_text()
    page = Page()
    page.feed(html)
    css = "\n".join(path.read_text() for path in SITE.glob("*.css"))
    page.references.update(re.findall(r'url\("?([^")]+)', css))
    for script in SITE.glob("*.js"):
        page.references.update(re.findall(r'"(#icon-[a-z-]+)"', script.read_text()))
    for ref in page.references:
        if ref.startswith("#"):
            assert ref[1:] in page.ids, f"Broken target {ref}"
        elif ref.startswith(WEB):
            assert (SITE / ref[len(WEB):]).exists(), ref
        elif ref.startswith("https://github.com/nafisfaysal/OpenSkydive/blob/main/"):
            path = ref.split("/blob/main/")[1].split("#")[0]
            assert (ROOT / path).is_file(), path
        elif not ref.startswith("https://"):
            assert (SITE / ref).is_file(), ref

    expected = [
        round(timings("targeting-compact.csv", "direct", "change", 30)),
        round(timings("targeting-compact.csv", "ocr", "change", 30)),
        timings("speech.csv", "hold", "change_ms", 10),
    ]
    reported = [float(n) for n in re.findall(r"<dd>([\d.]+)<span>ms</span></dd>", html)]
    assert reported == expected, f"Expected medians {expected}, found {reported}"
    print(f"Checked {len(page.references)} references, unique IDs and Practice medians {reported} ms.")


if __name__ == "__main__":
    main()
