# The surgery fixtures the render tests inject, built by the pipeline itself:
# reports/tests/tools/generate-surgery-fixtures.R runs the engine at the commit
# named in reports/tests/fixtures/neoipcr-commit and stores the dataset objects
# it returns. Reading these whole pipeline returns — not hand-shaped tables —
# means a renamed or re-typed column reaches the render tests as it reaches
# the report, and a fixture that no longer matches the engine fails the
# generator's own pin guard when it is regenerated.
surgery_engine_fixtures <- local(readRDS(file.path("..", "fixtures", "surgery-tables.rds")))
