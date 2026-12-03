"""Verify startup, the tab lock and game data reuse against a running Play page."""

import argparse
from pathlib import Path
from tempfile import TemporaryDirectory

from playwright.sync_api import sync_playwright


def wait_for_client(page):
    page.wait_for_function(
        """() => document.getElementById('status').hidden
                 || !document.getElementById('retry').hidden""",
        timeout=120_000,
    )
    if page.get_by_role("button", name="Retry").is_visible():
        raise RuntimeError(page.get_by_role("status").inner_text())


def cached_game_data(page):
    return page.evaluate(
        """() => Object.values(Module.preloadResults).some(result => result.fromCache)"""
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url", help="URL of the Play page, including its trailing slash")
    parser.add_argument("--channel", default="chrome", help="Playwright Chromium channel")
    args = parser.parse_args()

    with TemporaryDirectory(prefix="rookhaven-browser-qa-") as directory, sync_playwright() as playwright:
        profile = Path(directory) / "profile"

        def open_context():
            return playwright.chromium.launch_persistent_context(
                profile,
                channel=args.channel,
                headless=True,
                args=["--enable-unsafe-swiftshader", "--use-angle=swiftshader"],
            )

        with open_context() as context:
            page = context.pages[0]
            page.goto(args.url, wait_until="domcontentloaded")
            wait_for_client(page)
            assert not cached_game_data(page), "A fresh profile should download game data"

            other = context.new_page()
            other.goto(args.url, wait_until="domcontentloaded")
            other.get_by_text("Rookhaven is already open in another tab.", exact=True).wait_for()
            other.close()

            page.goto("about:blank")
            page.goto(args.url, wait_until="domcontentloaded")
            wait_for_client(page)
            assert cached_game_data(page), "The same tab should reopen Play and reuse game data"

        with open_context() as context:
            page = context.pages[0]
            page.goto(args.url, wait_until="domcontentloaded")
            wait_for_client(page)
            assert cached_game_data(page), "Game data should remain cached after a browser restart"

    print("Cold startup, second-tab lock, navigation and persistent game-data cache passed.")


if __name__ == "__main__":
    main()
