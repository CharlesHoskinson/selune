# Primary Web Source: https://frama-c.com/html/get-frama-c.html

- **URL:** https://frama-c.com/html/get-frama-c.html
- **Retrieved via:** `scrapling extract get --ai-targeted`

[![](/assets/img/frama-c.png)Frama-C](/index.html "Frama-C")  

* [Features](/html/kernel-plugin.html)
* [Documentation](/html/documentation.html)
* [Publications](/html/publications.html)
* [Blog](/blog/index.html)
* [Jobs](/html/jobs.html)
* [Contact](/html/contact.html)
* [Download](/html/get-frama-c.html)

 

Get Frama-C
===========

Package installation
--------------------

### Linux

 

### macOS

```
# Download the Frama-C installation package

# Make it executable:
chmod +x frama-c-linux-x86-64-33.0-Arsenic.run

# Run the installer
sudo ./frama-c-linux-x86-64-33.0-Arsenic.run
```

```
# Download the Frama-C installation package for ARM or x86

# Install it:
open frama-c-macos-arm-33.0-Arsenic.pkg # ARM
open frama-c-macos-x86-33.0-Arsenic.pkg # x86

# Download the Frama-C GUI installation package
# Install it from the GUI, typically in /Applications
```

Issues? Problems?   
For detailed installation instructions,  [click here](https://git.frama-c.com/pub/frama-c/blob/master/INSTALL.md#installing-frama-c-via-packages)    
For posting a new issue in our bug tracking system,  [click here](https://git.frama-c.com/pub/frama-c/issues)

Opam installation
-----------------

### Linux

 

### macOS

 

### Windows (WSL)

```
# 1. Install opam (OCaml package manager)
sudo apt install opam # or dnf, pacman, etc.

# Or you can download an opam binary, put it in the PATH
# and run it directly (no sudo required)

# 2. Initialize opam (install an OCaml compiler)
opam init --compiler 4.14.1 # may take a while
eval $(opam env)

# 3. Install Frama-C (including dependencies)
opam install frama-c # opam will install system package dependencies;
                     # may require sudo
```

```
# 1. Install Homebrew

# 2. Install required dependencies for Frama-C
brew install opam gmp

# 3. Install recommended dependencies for Frama-C
brew install graphviz zmq

# 4. Initialize opam (install an OCaml compiler)
opam init --compiler 4.14.1 # may take a while
eval $(opam env)

# 5. Finally install Frama-C
opam install frama-c
```

```
# 1. Prepare opam installation
sudo apt update && sudo apt upgrade
sudo apt install make m4 gcc opam

# 2. opam setup
opam init --disable-sandboxing --shell-setup
eval $(opam env)
opam install -y opam-depext

# 3. Install graphical dependencies
opam depext --install -y lablgtk3 lablgtk3-sourceview3

# 4. Install Frama-C
opam depext --install -y frama-c

# On WSL2, run the GUI as: GDK_BACKEND=x11 frama-c-gui
```

Issues? Problems?   
For detailed installation instructions,  [click here](https://git.frama-c.com/pub/frama-c/blob/master/INSTALL.md#installing-frama-c-via-opam)    
For posting a new issue in our bug tracking system,  [click here](https://git.frama-c.com/pub/frama-c/issues)

#### Frama-C

* [Source distribution](/download/frama-c-source-dist.tar.gz)
* [User manual](/download/frama-c-user-manual.pdf)
* [All Releases](/html/framac-versions.html)
* [All sources distributions](/html/direct-source-distributions.html)
* [Public GitLab](https://git.frama-c.com/pub/frama-c)

#### Beta version

* [Next stable release](/fc-versions/selenium.html)

#### ACSL

* [Reference](/download/acsl.pdf)
* [Frama-C implementation](/download/frama-c-acsl-implementation.pdf)
* [On GitHub](https://github.com/acsl-language/acsl)

#### Plug-ins

* [Development guide](/download/frama-c-plugin-development-guide.pdf)
* [ACSL Importer manual](/download/frama-c-acsl-importer-manual.pdf)
* [E-ACSL manual](/download/e-acsl/e-acsl-manual.pdf)
* [Eva manual](/download/frama-c-eva-manual.pdf)
* [RTE manual](/download/frama-c-rte-manual.pdf)
* [Volatile manual](/download/frama-c-volatile-manual.pdf)
* [WP manual](/download/frama-c-wp-manual.pdf)

[![](/assets/img/frama-c.png)](/index.html "Frama-C")  [![](/assets/img/mastodon-orange.png)](https://fosstodon.org/@frama_c) 

Copyright © 2007-2026 Frama-C. All Rights Reserved.

* [Terms Of Use](/html/terms-of-use.html)
* [Authors](/html/authors.html)
* [Acknowledgements](/html/acknowledgement.html)
