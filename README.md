# Stow on Steroids

## RANT

I tried to use `stow`, but when I setup all my _dotfiles_ and _configs_, I had _MASSIVE_ trouble to synchronise those into my mobile desktop (laptop). Currently, I'm using _OMARCHY_, that is massively *config* heavy, and `stow` allows that you create *packages* (that was my go to way to config), because I'm also interested into unify my macOS setup into the same _dotfiles_ repo.

## Problems with `stow` that I tried to solve

- When it's a fresh install, you clone you dotfiles into ~/dotfiles or ~/.dotfiles doesn't matter, and `stow` don't have a way to override all the currently configuration that already in place. The adopt feature `--adopt` changes your dotfiles configuration. This is only good if you are creating the dotfiles itself, but not for an install that I want to override the system's configs and put my dotfiles in there.
- I'm heavily using packages in `stow`. It's a feature. And allows you to organize better what packages you want to install for that particular system. Stow doesn't seems to deal "ok" with packages, although it's a `stow` feature.
- Finally, I want to keep track what packages I have installed, and those who don't. Stow doen't do this for me, but you have to look into the filesystem itself, if the dotfiles are being linked to the cloned dotfiles directory.

## WARNING!!!

This choice of using a _Makefile_ to automate the use of `stow` is deeply integrated in how I do things. Instead of a *wrapper* or a *new app*, I would rather automate using make targets and keep the commands clear, and this also documents what the project is doing using an external command. I do this as DevOps all the time, always keeping Makefiles inside the Developers repo to do deploy, staging, configuration of the dev environment, etc. So, I used the same approach for this project.

This is *NOT* considered a stable version of the automation yet. Use at your *own risk*. You could lose all your _dotfiles_!!! Or mess up the entire system. Keep in mind that you have to backup everything, and have a way to log into your system via another boot config.

## Prereqs

```bash
sudo pacman -Sy
sudo pacman -S stow
```

## Config file

- `packages.conf` format: `package:destination:state`
- empty destination ⇒ `$HOME`
- state is managed automatically by `sync`

## Common targets

```bash
make stow <packages>           # ex. make stow bash git; stow selected packages (uses destinations from packages.conf)
make unstow <packages>         # ex. make unstow bash; remove symlinks
make restow <packages>         # reapply the configuration
make dry-run <packages>        # preview without change
make stow-all                  # stow everything listed
make check                     # ensure stow installed and config initialized
make sync                      # recompute stowed/unstowed state from filesystem; this is particularly nice if you are settting up stow and having the same problems as me. You sync the already done work with stow and start using the automation from now on.
```

## Learn how to use it using

```bash
make help
```

or

```bash
make
```

that defaults to `make help`

## Conflict handling (biggest problem to stow IMO)

- Files: if a regular file blocks a symlink, it is backed up to `~/.dotfiles-backup/<timestamp>/` and replaced by the dotfiles symlink.
- Directories (first depth under each package, including `dot-*` mapping): existing real directories at the destination are backed up and replaced by symlinks to the package directory (e.g., `~/.config/git` → symlink to `~/.dotfiles/git/git`, `~/.config/omarchy/hooks` → symlink to `~/.dotfiles/omarchy-hooks/hooks`).

## Adopt (manual import)

```bash
make adopt <package>           # import existing files from destination into the package, then stow
```

Use adopt only to bring unmanaged system files into a package; normal stow already forces dotfiles to win.
