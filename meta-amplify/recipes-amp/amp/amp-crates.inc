# This file is NOT hand-written. It must be generated from amp/Cargo.lock
# by oe-core's cargo-update-recipe-crates.bbclass, which lists every
# crates.io dependency as a `crate://` SRC_URI entry with its checksum so
# bitbake's fetcher (not cargo itself) can vendor them offline.
#
# Generate/refresh it with (after a successful do_patch of this recipe):
#   bitbake -c update_crates amp
# then review and commit the resulting rewrite of this file.
#
# It starts empty - the build WILL fail at do_compile until this is
# populated, because cargo's --frozen vendored registry will be empty.
