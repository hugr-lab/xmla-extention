# Registers the xmla extension with DuckDB's build system.
#
# No EXTENSION_VERSION: DuckDB then takes it from git, the tag of a release or
# else the first 10 characters of the commit. hugr-lab/extensions publishes a
# build under that version and refuses one that does not match its commit.
#
# LOAD_TESTS registers <source>/test/sql as the sqllogictest path. It is back now
# that test/sql exists and has something to say; it was removed while the
# directory was absent, where the path being non-empty meant the build's own
# FATAL_ERROR did not fire and the unittest binary was simply handed a directory
# that globbed to nothing.
duckdb_extension_load(xmla
    SOURCE_DIR ${CMAKE_CURRENT_LIST_DIR}
    LOAD_TESTS
)
