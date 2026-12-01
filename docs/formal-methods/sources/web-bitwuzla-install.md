# Primary Web Source: https://bitwuzla.github.io/docs/install.html

- **URL:** https://bitwuzla.github.io/docs/install.html
- **Retrieved via:** `scrapling extract get --ai-targeted`

[Bitwuzla](index.html)

0.9.1

* [Installation and Build Instructions](#)
  + [Building Bitwuzla on Linux and macOS](#building-bitwuzla-on-linux-and-macos)
  + [Python Bindings](#python-bindings)
    - [Install latest version from PyPi](#install-latest-version-from-pypi)
    - [Install latest version from source with pip](#install-latest-version-from-source-with-pip)
    - [Building without pip](#building-without-pip)
  + [Building Bitwuzla for Windows](#building-bitwuzla-for-windows)
  + [API Documentation](#api-documentation)
  + [Code Coverage Reports](#code-coverage-reports)
* [Command Line Interface](binary.html)
* [API Documentation](api.html)

* [References](references.html)

[Bitwuzla](index.html)

* Installation and Build Instructions

---

Installation and Build Instructions[](#installation-and-build-instructions "Link to this heading")
===================================================================================================

Building Bitwuzla on Linux and macOS[](#building-bitwuzla-on-linux-and-macos "Link to this heading")
-----------------------------------------------------------------------------------------------------

```
# Clone Bitwuzla repository
git clone https://github.com/bitwuzla/bitwuzla
cd bitwuzla

# Configure Bitwuzla release build
./configure.py

# Build and install
cd build && ninja install   # or just `ninja` to only build Bitwuzla
```

Note

If Bitwuzla is not installed, you can find the binary in `build/src/main/`
and the library in `build/src/`.

* **Required Dependencies**

  + [Python >= 3.7](https://www.python.org)
  + [Meson >= 0.64](https://mesonbuild.com)
  + [Ninja](https://ninja-build.org)
  + [pkg-config](https://www.freedesktop.org/wiki/Software/pkg-config/)
  + [GMP >= v6.3 (GNU Multi-Precision arithmetic library)](https://gmplib.org)
  + [MPFR >= v4.2.1 (GNU Multiple Precision Floating-Point Reliable Library)](https://www.mpfr.org)
  + [CaDiCaL >= 1.5.0](https://github.com/arminbiere/cadical)
  + [SymFPU](https://github.com/martin-cs/symfpu)
  + [googletest](https://github.com/google/googletest) (debug, testing)
* **Optional Dependencies**

  + [CryptoMiniSat](https://github.com/msoos/cryptominisat)
  + [Kissat](https://github.com/arminbiere/kissat)

Note

If the build system does not find CaDiCaL or SymFPU, it will fall back to
downloading and building a suitable version itself.

Python Bindings[](#python-bindings "Link to this heading")
-----------------------------------------------------------

### Install latest version from PyPi[](#install-latest-version-from-pypi "Link to this heading")

```
pip install bitwuzla
```

### Install latest version from source with pip[](#install-latest-version-from-source-with-pip "Link to this heading")

```
# Clone Bitwuzla repository
git clone https://github.com/bitwuzla/bitwuzla
cd bitwuzla

# Build and install Bitwuzla Python bindings
pip install .
```

For how to use the Python bindings, please refer to the [Python API Documentation](python/api.html#python-api).

* **Required Dependencies**

  + [cython >= 3.0.0](https://pypi.org/project/Cython)
  + [meson-python](https://pypi.org/project/meson-python)

### Building without pip[](#building-without-pip "Link to this heading")

```
# Clone Bitwuzla repository
git clone https://github.com/bitwuzla/bitwuzla
cd bitwuzla

./configure.py --python

# Build Python bindings
cd build && ninja python-bindings
```

Note

The Python module can be found in `build/src/api/python/`.

Building Bitwuzla for Windows[](#building-bitwuzla-for-windows "Link to this heading")
---------------------------------------------------------------------------------------

Bitwulzla can be either cross-compiled via Mingw-w64 or MSYS2.

* **Required Dependencies**

The following mingw packages are required to compile Bitwuzla for Windows:

> * mingw-w64-x86\_64-gcc
> * mingw-w64-x86\_64-gmp
> * mingw-w64-x86\_64-meson
> * mingw-w64-x86\_64-mpfr
> * mingw-w64-x86\_64-ninja
> * mingw-w64-x86\_64-python3
> * mingw-w64-x86\_64-cython (optional for Python bindings)
> * mingw-w64-x86\_64-gtest (optional for debug builds)
> * mingw-w64-x86\_64-python-pytest (optional for debug builds)

On **arm64** machines, replace x86\_64 with aarch64 for the packages above.
After setting up the MSYS2 environment, follow the Linux/macOS building
instructions.
For cross-compilation add flag –win64 to the configure line.

```
# Clone Bitwuzla repository
git clone https://github.com/bitwuzla/bitwuzla
cd bitwuzla

# Configure Bitwuzla release build
./configure.py --win64

# Build and install
cd build && ninja
```

API Documentation[](#api-documentation "Link to this heading")
---------------------------------------------------------------

The documentation for the latest stable release is available at:
<https://bitwuzla.github.io/docs>

You can build the documentation from the repository as follows.

```
./configure.py --docs --python

cd build && ninja docs
```

The documentation can be found in `build/docs/`.

* **Required Dependencies**

  + [Doxygen](https://www.doxygen.nl)
  + [Sphinx >= 1.2](https://www.sphinx-doc.org)
  + [sphinxcontrib-bibtex](https://sphinxcontrib-bibtex.readthedocs.io)
  + [sphinx-tabs](https://sphinx-tabs.readthedocs.io)
  + [sphinx-rtd-theme](https://sphinx-rtd-theme.readthedocs.io)
  + [Breathe](https://breathe.readthedocs.io)

Note

Configure with `--python` to include the documentation for the Python
bindings.

Code Coverage Reports[](#code-coverage-reports "Link to this heading")
-----------------------------------------------------------------------

```
# Generate code coverage reports for debug build
./configure.py debug --coverage

cd build && meson test && ninja coverage
```

Note

The code coverage reports can be found in `build/meson-logs/`.

[Previous](index.html "Bitwuzla Documentation")
[Next](binary.html "Command Line Interface")

---

© Copyright 2026, the authors of Bitwuzla.

Built with [Sphinx](https://www.sphinx-doc.org/) using a
[theme](https://github.com/readthedocs/sphinx_rtd_theme)
provided by [Read the Docs](https://readthedocs.org).
