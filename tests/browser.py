"""Run with the app listening at the URL supplied on the command line."""
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from playwright.sync_api import expect, sync_playwright


def check(page, folder):
    errors = []
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.on("console", lambda msg: errors.append(msg.text) if "[shiny] Error" in msg.text else None)
    page.goto(sys.argv[1])
    page.wait_for_selector("#data_file.shiny-bound-input", state="attached")
    page.set_input_files("#data_file", folder / "first.sas7bdat")
    preview = page.locator("#preview_table")
    queries = page.locator("#dq_table")
    settings = page.locator("#dq_plan")
    summary = page.locator("#dq_summary")
    target = preview.locator(".dq-target")
    search = preview.locator('input[type="search"]').first
    tab = page.locator('a[data-value="Data Queries"]')
    expect(preview.locator("tbody tr")).to_have_count(25)
    page.check("#dq_highlight")
    expect(page.locator("#dq_preview_status")).to_contain_text("Run Checks")
    tab.click()
    expect(page.locator("#dq_status")).to_contain_text("No checks")
    page.click("#dq_run")
    expect(queries.locator("tbody tr")).to_have_count(3)
    expect(queries.locator("b")).to_have_count(0)
    expect(summary).to_contain_text("5 Reasons")
    # Sorting the query table must keep the link to the original file.
    queries.locator(".dataTables_scrollHead th").nth(1).click()
    page.select_option("#dq_method", "scale")
    expect(queries.locator("tbody tr")).to_have_count(1)
    queries.locator("tbody tr").click()
    expect(target).to_have_text("265")
    expect(preview).to_contain_text("76 to 81")
    expect(preview.locator(".dq-warning")).to_have_count(3)
    tip = page.locator("#dq-tooltip")
    target.locator("button").focus()
    for text in ("Q1 22.5", "raw MAD 2.5", "26.5"):
        expect(tip).to_contain_text(text)
    page.keyboard.press("Escape")
    expect(tip).to_be_hidden()
    preview.locator(".dq-warning").last.hover()
    expect(tip).to_contain_text("<b>ok</b>")
    expect(tip.locator("b")).to_have_count(0)

    # Sort, filter out the target, then follow another query to the same row.
    preview.locator(".dataTables_scrollHead th").first.click()
    preview.locator(".dataTables_scrollHead th").first.click()
    expect(preview.locator("tbody tr").first.locator("td").first).to_have_text("81")
    search.fill("Yes")
    expect(page.locator("#row_count")).to_have_text("Showing 80 of 81 rows")
    expect(preview.locator(".dq-warning")).to_have_count(0)
    tab.click()
    page.select_option("#dq_method", "all")
    page.select_option("#dq_variable", "3")
    expect(queries.locator("tbody tr")).to_have_count(1)
    expect(queries.locator("tbody")).to_contain_text("SEX")
    queries.locator("tbody tr").click()
    expect(target).to_have_text("2")
    expect(search).to_have_value("")
    expect(preview.locator("tbody tr").first.locator("td").first).to_have_text("81")

    # Switch label modes, hide the queried column and navigate to it again.
    page.check('input[name="display_mode"][value="raw"]')
    expect(preview.locator(".dataTables_scrollHead")).not_to_contain_text("Body mass")
    page.evaluate("$('#show_cols')[0].selectize.setValue(['ID'])")
    expect(preview.locator("tbody tr").first.locator("td")).to_have_count(1)
    tab.click()
    queries.locator("tbody tr").click()
    expect(target).to_have_text("2")
    expect(preview.locator(".dq-warning")).to_have_count(1)

    tab.click()
    page.click('summary:text("Detection settings")')
    bmi = settings.locator("tbody tr").filter(has_text="BMI")
    bmi.locator(".dq-type").select_option("Identifier")
    expect(bmi.locator('input:checked')).to_have_count(0)
    expect(page.locator("#dq_status")).to_contain_text("Settings changed")
    settings.locator("tbody tr").filter(has=page.get_by_text("SEX", exact=True)).locator('[value="exclude"]').check()
    page.click("#dq_run")
    expect(summary).to_contain_text("1 Cells flagged")
    page.click("#dq_reset")
    expect(bmi.locator('input:checked')).to_have_count(4)
    page.click("#dq_run")
    expect(summary).to_contain_text("3 Cells flagged")

    page.click('summary:text("Advanced thresholds")')
    page.fill("#dq_multiplier", "0")
    page.click("#dq_run")
    expect(page.locator(".shiny-notification-error")).to_be_visible()
    expect(page.locator("#dq_status")).to_contain_text("Settings changed")
    page.click("#dq_reset")
    expect(page.locator("#dq_multiplier")).to_have_value("3")

    # Repeated records across pages. Matching includes hidden ID values even
    # when they are excluded from variable-level checks.
    copies = page.locator("#dq_duplicates")
    page.set_input_files("#data_file", folder / "duplicates.sas7bdat")
    expect(page.locator("#file_info")).to_contain_text("duplicates.sas7bdat")
    page.click('a[data-value="Data preview"]')
    page.evaluate("$('#show_cols')[0].selectize.setValue(['BMI'])")
    expect(preview.locator("tbody tr").first.locator("td")).to_have_count(1)
    tab.click()
    settings.locator("tbody tr").filter(has=page.get_by_text("ID", exact=True)).locator('[value="exclude"]').check()
    page.click("#dq_run")
    expect(summary).to_contain_text("2 Duplicate groups")
    expect(summary).to_contain_text("5 Rows in duplicate groups")
    expect(summary).to_contain_text("5 Observations flagged")
    expect(summary).to_contain_text("0 Cells flagged")
    expect(copies.locator("tbody tr")).to_have_count(5)
    copies.locator("thead th").nth(1).click()
    copies.locator("tbody tr").filter(has=page.locator("td:nth-child(2)", has_text="83")).click()
    expect(preview).to_contain_text("76 to 83")
    expect(preview.locator("tr.dq-target td")).to_have_text("20.5")
    expect(preview.locator(".dq-copy")).to_have_count(3)
    preview.locator("tr.dq-target .dq-copy").focus()
    expect(tip).to_contain_text("Original row 83")
    expect(tip).to_contain_text("All 4 original columns match row 2.")
    tab.click()
    page.uncheck("#dq_check_duplicates")
    expect(page.locator("#dq_status")).to_contain_text("Settings changed")
    page.click("#dq_run")
    expect(copies).to_be_hidden()
    expect(summary).not_to_contain_text("Duplicate groups")
    page.click("#dq_reset")
    expect(page.locator("#dq_check_duplicates")).to_be_checked()
    page.click("#dq_run")
    expect(copies).to_be_visible()

    page.set_input_files("#data_file", folder / "clean.sas7bdat")
    expect(page.locator("#file_info")).to_contain_text("clean.sas7bdat")
    expect(page.locator("#dq_status")).to_contain_text("No checks")
    expect(summary).to_be_empty()
    expect(queries).to_be_hidden()
    expect(copies).to_be_hidden()
    page.click("#dq_run")
    expect(page.locator("#dq_status")).to_contain_text("No cells flagged")
    page.click('a[data-value="Data preview"]')
    expect(preview.locator("tbody tr")).to_have_count(25)
    expect(preview.locator(".dq-warning, .dq-target")).to_have_count(0)
    page.click('a[data-value="Codebook"]')
    expect(page.locator("#codebook_table tbody")).to_contain_text("BMI")
    assert not errors, errors


with tempfile.TemporaryDirectory() as tmp, sync_playwright() as playwright:
    # haven's deprecated writer is only used to create temporary test fixtures.
    subprocess.run(["Rscript", "-e", """
      d <- data.frame(ID = 1:81, BMI = c(rep(seq(20, 29.5, .5), 4), 265),
                      SEX = c(rep(0:1, 40), 2), note = c(rep("Yes", 80), "<b>ok</b>"))
      attr(d$BMI, "label") <- "Body mass"
      suppressWarnings(haven::write_sas(d, "first.sas7bdat"))
      suppressWarnings(haven::write_sas(d[1:80, ], "clean.sas7bdat"))
      suppressWarnings(haven::write_sas(d[c(1:80, 1, 1, 2), ], "duplicates.sas7bdat"))
    """], cwd=tmp, check=True)
    browser = playwright.chromium.launch(executable_path=shutil.which("chromium"))
    expect.set_options(timeout=6000)
    check(browser.new_page(viewport={"width": 1500, "height": 1000}), Path(tmp))
    browser.close()
    print("Browser checks passed")
