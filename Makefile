SHELL := /bin/bash

# Paths and tools
STOW_DIR ?= $(CURDIR)
TARGET ?= $(HOME)
CONFIG_FILE ?= $(STOW_DIR)/packages.conf

# Stow configuration
STOW ?= stow
STOW_FLAGS ?= -v -t $(TARGET) -d $(STOW_DIR)
EXTRA_STOW_FLAGS ?=

# Auto-detect if package has dot-prefixed files
has_dotfiles = $(shell [ -d "$(STOW_DIR)/$(1)" ] && find "$(STOW_DIR)/$(1)" -maxdepth 1 -name "dot-*" | grep -q . && echo --dotfiles || echo "")

# Legacy flags for compatibility
stow-flag = "-S"
unstow-flag = "-D"
restow-flat = "-R"

# Discover packages (all top-level dirs except .git, .github, etc.)
packages = $(shell find $(STOW_DIR) -maxdepth 1 -type d ! -name '.*' ! -path '$(STOW_DIR)' -exec basename {} \;)
pkg-list = $(packages)

.DEFAULT_GOAL := help
.PHONY: help check list stow unstow restow adopt dry-run stow-all unstow-all restow-all sync $(pkg-list)
FORCE:

help: ## Show available targets
	@awk 'BEGIN {FS = ":.*## "; printf "Dotfiles Makefile\n\nTargets:\n"} /^[a-zA-Z0-9_-]+:.*##/ { printf "  %-20s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

check: ## Verify stow is installed and paths are correct
	@command -v $(STOW) >/dev/null || { echo "Error: GNU stow not found. Install with: sudo apt install stow"; exit 1; }
	@[ -d "$(STOW_DIR)" ] || { echo "Error: STOW_DIR not found: $(STOW_DIR)"; exit 1; }
	@echo "✓ STOW_DIR = $(STOW_DIR)"
	@echo "✓ TARGET   = $(TARGET)"
	@echo "✓ PACKAGES = $(pkg-list)"
	@# Initialize/sync packages.conf: ensure all packages have entries
	@touch "$(CONFIG_FILE)"
	@for p in $(pkg-list); do \
		grep -q "^$$p:" "$(CONFIG_FILE)" || echo "$$p::unstowed" >> "$(CONFIG_FILE)"; \
	done
	@echo "✓ Config synced: $(CONFIG_FILE)"

list: ## List all available packages
	@printf "%s\n" $(pkg-list)

# Helper: Run stow command on specified packages
# Usage: $(call run_stow,STOW_FLAGS,PACKAGES)
define run_stow
	for p in $(2); do \
		dest=$$(awk -F: -v pkg="$$p" '$$1==pkg{print $$2; exit}' $(CONFIG_FILE)); \
		[ -n "$$dest" ] && dest=$$(eval echo "$$dest") || dest="$(TARGET)"; \
		dotflag=""; \
		if find "$(STOW_DIR)/$$p" -maxdepth 1 -name 'dot-*' -print -quit | grep -q .; then dotflag="--dotfiles"; fi; \
		FLAGS="-v -t $$dest -d $(STOW_DIR) $$dotflag"; \
		echo "==> $(1) $$p (dest=$$dest)"; \
		$(STOW) $(1) $$FLAGS $(EXTRA_STOW_FLAGS) $$p; \
	done; \
	flags="$(1)"; pkgs="$(2)"; \
	if [ "$$flags" = "-D" ]; then \
		$(MAKE) --no-print-directory sync STATE=unstowed PKG="$$pkgs"; \
	elif [ "$$flags" = "-n" ]; then \
		:; \
	else \
		$(MAKE) --no-print-directory sync STATE=stowed PKG="$$pkgs"; \
	fi
endef

stow: check ## Stow packages: make stow pkg="zsh nvim" or make stow (all)
	@echo "==> Stowing packages..."; \
	PKGS="$(if $(pkg),$(pkg),$(pkg-list))"; \
	for p in $$PKGS; do \
		if [ ! -d "$(STOW_DIR)/$$p" ]; then \
			echo "Error: Package '$$p' not found in $(STOW_DIR)"; \
			echo "If you want to import it from your system, use: make adopt pkg=\"$$p\""; \
			exit 1; \
		fi; \
		dest=$$(awk -F: -v pkg="$$p" '$$1==pkg{print $$2; exit}' $(CONFIG_FILE)); \
		[ -n "$$dest" ] && dest=$$(eval echo "$$dest") || dest="$(TARGET)"; \
		dotflag=""; \
		if find "$(STOW_DIR)/$$p" -maxdepth 1 -name 'dot-*' -print -quit | grep -q .; then dotflag="--dotfiles"; fi; \
		FLAGS="-v -t $$dest -d $(STOW_DIR) $$dotflag"; \
		# Prepare backup dir and ensure top-level directories at dest become symlinks \
		backup_dir="$${HOME}/.dotfiles-backup/$$(date +%Y%m%d_%H%M%S)"; \
		pkgroot=$$(cd "$(STOW_DIR)/$$p" && pwd -P); \
		destabs=$$(cd "$$dest" && pwd -P); \
		while IFS= read -r -d '' d; do \
			base=$$(basename "$$d"); \
			mapped=$$( [[ "$$base" == dot-* ]] && echo ".$${base#dot-}" || echo "$$base" ); \
			target_dir="$$destabs/$$mapped"; \
			if [ -d "$$target_dir" ] && [ ! -L "$$target_dir" ]; then \
				echo "    Backing up directory: $$target_dir"; \
				mkdir -p "$$backup_dir"; \
				mv "$$target_dir" "$$backup_dir/$$mapped"; \
			fi; \
		done < <(find "$$pkgroot" -maxdepth 1 -mindepth 1 -type d -print0 2>/dev/null); \
		# Detect conflicts for files; back up conflicting regular files only when needed \
		output=$$($(STOW) -n -S $$FLAGS $(EXTRA_STOW_FLAGS) $$p 2>&1); \
		if echo "$$output" | grep -q "would cause conflicts"; then \
			echo "  ⚠ Conflicts detected for $$p - backing up and removing conflicting system files..."; \
			mkdir -p "$$backup_dir"; \
			while IFS= read -r -d '' item; do \
				relpath="$${item#$$pkgroot/}"; \
				mapped=$$( [[ "$$relpath" == dot-* ]] && echo ".$${relpath#dot-}" || echo "$$relpath" ); \
				target_file="$$destabs/$$mapped"; \
				if [ -e "$$target_file" ] && [ ! -L "$$target_file" ]; then \
					echo "    Backing up file: $$target_file"; \
					target_dir="$$backup_dir/$$(dirname "$$mapped")"; \
					mkdir -p "$$target_dir"; \
					mv "$$target_file" "$$backup_dir/$$mapped"; \
				fi; \
			done < <(find "$$pkgroot" -mindepth 1 -type f -print0 2>/dev/null); \
		fi; \
		# Perform stow after backups so symlinks can be created \
		$(STOW) -S $$FLAGS $(EXTRA_STOW_FLAGS) $$p; \
	done; \
	$(MAKE) --no-print-directory sync STATE=stowed PKG="$$PKGS"; \
	echo "✓ Done!"

unstow: check ## Unstow packages: make unstow pkg="zsh nvim" or make unstow (all)
	@echo "==> Unstowing packages..."
	@$(call run_stow,-D,$(if $(pkg),$(pkg),$(pkg-list)))
	@echo "✓ Done!"

restow: check ## Restow packages: make restow pkg="zsh nvim" or make restow (all)
	@echo "==> Restowing packages..."
	@$(call run_stow,-R,$(if $(pkg),$(pkg),$(pkg-list)))
	@echo "✓ Done!"

adopt: check ## Adopt existing files into dotfiles: make adopt pkg="zsh nvim"
	@[ -n "$(pkg)" ] || { echo "Usage: make adopt pkg=\"name [name...]\""; exit 2; }
	@echo "==> Adopting packages (importing system files into dotfiles)..."; \
	for p in $(pkg); do \
		if [ ! -d "$(STOW_DIR)/$$p" ]; then \
			echo "Error: Package '$$p' not found in $(STOW_DIR)"; \
			echo "Create the package directory first: mkdir -p $(STOW_DIR)/$$p"; \
			exit 1; \
		fi; \
		dest=$$(awk -F: -v pkg="$$p" '$$1==pkg{print $$2; exit}' $(CONFIG_FILE)); \
		[ -n "$$dest" ] && dest=$$(eval echo "$$dest") || dest="$(TARGET)"; \
		dotflag=""; \
		if find "$(STOW_DIR)/$$p" -maxdepth 1 -name 'dot-*' -print -quit | grep -q .; then dotflag="--dotfiles"; fi; \
		FLAGS="-v -t $$dest -d $(STOW_DIR) $$dotflag"; \
		echo "==> --adopt $$p"; \
		$(STOW) --adopt -S $$FLAGS $(EXTRA_STOW_FLAGS) $$p; \
	done; \
	$(MAKE) --no-print-directory sync STATE=stowed PKG="$(pkg)"; \
	echo "✓ Done!"

dry-run: check ## Preview stow actions: make dry-run pkg="nvim" or make dry-run (all)
	@$(call run_stow,-n,$(if $(pkg),$(pkg),$(pkg-list)))

# Sync packages.conf state for one or more packages
# Detection mirrors Stow's behavior: walks package tree and checks if symlinks exist in target
sync: check ## Sync state: make sync STATE=stowed|unstowed PKG="bash nvim" (defaults to all)
	@STATE_DEF="$(if $(STATE),$(STATE),$(state))"; PKGS="$(if $(PKG),$(PKG),$(if $(pkg),$(pkg),$(pkg-list)))"; MAP="$(CONFIG_FILE).state.tmp"; \
	: > "$$MAP"; \
	for p in $$PKGS; do \
		pkgroot=$$(cd "$(STOW_DIR)/$$p" 2>/dev/null && pwd -P); \
		[ -n "$$pkgroot" ] || { echo "Skip $$p (missing package dir)"; continue; }; \
		dest=$$(awk -F: -v pkg="$$p" '$$1==pkg{print $$2; exit}' $(CONFIG_FILE)); \
		[ -n "$$dest" ] || dest="$(TARGET)"; \
		dest=$$(eval echo "$$dest"); \
		dest=$$(cd "$$dest" 2>/dev/null && pwd -P); \
		[ -d "$$dest" ] || dest=""; \
		state="$$STATE_DEF"; \
		if [ -z "$$state" ]; then \
			if [ -n "$$dest" ]; then \
				found=0; \
				while IFS= read -r -d '' item; do \
					relpath="$${item#$$pkgroot/}"; \
					if [[ "$$relpath" == dot-* ]]; then \
						targname=".$${relpath#dot-}"; \
					else \
						targname="$$relpath"; \
					fi; \
					candidate="$$dest/$$targname"; \
					if [ -e "$$candidate" ] || [ -L "$$candidate" ]; then \
						if [ -L "$$candidate" ]; then \
							link_target=$$(readlink -f "$$candidate" 2>/dev/null); \
							[ -n "$$link_target" ] && case "$$link_target" in \
								"$$pkgroot"/*) found=1; break;; \
							esac; \
						fi; \
					fi; \
				done < <(find "$$pkgroot" -mindepth 1 \( -type f -o -type l -o -type d \) -print0 2>/dev/null); \
				[ $$found -eq 1 ] && state=stowed || state=unstowed; \
			else \
				state=unstowed; \
			fi; \
		else \
			case "$$state" in stowed|unstowed) ;; *) echo "Error: state must be 'stowed' or 'unstowed'"; rm -f "$$MAP"; exit 2;; esac; \
		fi; \
		printf "%s %s\n" "$$p" "$$state" >> "$$MAP"; \
	done; \
	awk -F: -v OFS=: -v map="$$MAP" 'BEGIN{ while ((getline line < map) > 0) { n=split(line,a,/ /); if(n>=2) m[a[1]]=a[2]; } } { if ($$1 in m) $$3=m[$$1]; print }' $(CONFIG_FILE) > $(CONFIG_FILE).tmp && mv $(CONFIG_FILE).tmp $(CONFIG_FILE); \
	rm -f "$$MAP"; \
	echo "✓ Synced state for: $$PKGS"

stow-all: check ## Alias for stow (all packages)
	@$(MAKE) --no-print-directory stow

unstow-all: check ## Alias for unstow (all packages)
	@$(MAKE) --no-print-directory unstow

restow-all: check ## Alias for restow (all packages)
	@$(MAKE) --no-print-directory restow

# Pattern rules for convenience: make stow-nvim, make unstow-zsh, etc.
stow-%: check ## Stow single package: make stow-<pkg>
	@$(MAKE) --no-print-directory stow pkg="$*"

unstow-%: check ## Unstow single package: make unstow-<pkg>
	@$(MAKE) --no-print-directory unstow pkg="$*"

restow-%: check ## Restow single package: make restow-<pkg>
	@$(MAKE) --no-print-directory restow pkg="$*"


# ============================================================================
# Config-based package targets
# Package-specific settings are read from packages.conf
# ============================================================================

# Helper functions to get destination and state from packages.conf
define get_pkg_dest
$(shell awk -F: -v p="$(1)" '$$1==p{print $$2; exit}' $(CONFIG_FILE))
endef

define get_pkg_state
$(shell awk -F: -v p="$(1)" '$$1==p{print $$3; exit}' $(CONFIG_FILE))
endef

# Generate targets dynamically from config file
$(foreach pkg,$(pkg-list),$(eval $(call make_pkg_target,$(pkg))))

define make_pkg_target
$(1): FORCE
	@echo "==> Stowing $(1) ($(call get_pkg_state,$(1)))"
	@dotflag=""; if find "$(STOW_DIR)/$(1)" -maxdepth 1 -name 'dot-*' -print -quit | grep -q .; then dotflag="--dotfiles"; fi; \
	$(STOW) -S -v $(if $(call get_pkg_dest,$(1)),-t $(call get_pkg_dest,$(1))) -d $(STOW_DIR) $$dotflag $(EXTRA_STOW_FLAGS) $(1)
endef
