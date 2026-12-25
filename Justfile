# Open a dev server
dev: install-deps
    npm run dev

# Create a final build of the site
build: check
    npm run build

# Serve an html build of the site
preview: build
    npm run preview

# Install npm dependencies
install-deps:
    npm ci

# Check formatting/linting
check: install-deps
    nix flake check
    npm run format:check
    npm run lint

# Autofix formatting issues
fix: install-deps
    nix fmt
    npm run format

# TODO: consider implementing something like
# https://astro-paper.pages.dev/posts/setting-dates-via-git-hooks/
# to automate dating posts
# Copy date to clipboard for {pub,mod}DateTime
@date:
    just date-{{ os() }}
    echo "Copied ISO-8601 datetime to clipboard"

# Thanks to https://www.garretfick.com/blog/cross-platform-justfiles
# for the cross platform trick!
[private]
@date-macos:
    date --iso-8601=seconds | tr -d '\n' | pbcopy
