# Primary Web Source: https://saw.galois.com/

- **URL:** https://saw.galois.com/
- **Retrieved via:** `scrapling extract get --ai-targeted`

For the complete documentation index, see [llms.txt](https://tools.galois.com/llms.txt). Markdown versions of documentation pages are available by appending `.md` to page URLs.

[Skip to content](#gitbook-main-content)

[![Logo](https://tools.galois.com/~gitbook/image?url=https%3A%2F%2F2889654759-files.gitbook.io%2F%7E%2Ffiles%2Fv0%2Fb%2Fgitbook-x-prod.appspot.com%2Fo%2Forganizations%252FOKpco5V1fngn2MK4lcSF%252Fsites%252Fsite_klLMc%252Flogo%252FsqeDeIuPrVUJOvs0rJ1L%252Fgalois-logo1.png%3Falt%3Dmedia%26token%3D6fed0665-2fde-46df-87ad-fc83b9a838be&width=260&dpr=3&quality=100&sign=a050e25d9bc86941e23bf0e97b1fb2f1&sv=3)![Logo](https://tools.galois.com/~gitbook/image?url=https%3A%2F%2F2889654759-files.gitbook.io%2F%7E%2Ffiles%2Fv0%2Fb%2Fgitbook-x-prod.appspot.com%2Fo%2Forganizations%252FOKpco5V1fngn2MK4lcSF%252Fsites%252Fsite_klLMc%252Flogo%252FsqeDeIuPrVUJOvs0rJ1L%252Fgalois-logo1.png%3Falt%3Dmedia%26token%3D6fed0665-2fde-46df-87ad-fc83b9a838be&width=260&dpr=3&quality=100&sign=a050e25d9bc86941e23bf0e97b1fb2f1&sv=3)](/)

`⌘Ctrl``k`

[Galois Website](https://galois.com)

More

Copy

On this page

1. [SAW](/saw)

SAW: The Software Analysis Workbench
====================================

What is SAW?
------------

The Software Analysis Workbench (SAW) is a tool that provides the ability to formally verify properties of code written in C, Java, Rust, and [Cryptol](/cryptol). It leverages automated SAT and SMT solvers to make this process as automated as possible, and provides a scripting language, called SAWScript, to enable verification to scale up to more complex systems. We also provide a remote procedure call (RPC) API and offer a [Python library](https://pypi.org/project/saw-client/) that interfaces with the RPC API.

[**View on GitHub**](https://github.com/GaloisInc/saw-script) [**Download**](/saw/download/get-saw)

![](https://tools.galois.com/~gitbook/image?url=https%3A%2F%2F490258533-files.gitbook.io%2F%7E%2Ffiles%2Fv0%2Fb%2Fgitbook-x-prod.appspot.com%2Fo%2Fspaces%252FUApIrUvk02G42EmQuRHP%252Fuploads%252FpwX5NJ4knFU4ZZPJh84D%252FFrame%25201000007313.png%3Falt%3Dmedia%26token%3D7c66067e-6537-44f2-a18e-64d238673674&width=768&dpr=3&quality=100&sign=a742837fa658762b380aa5351d5c9abc&sv=3)

Core Features and Capabilities
------------------------------

* **Comprehensive Assurance:** As a formal verification tool, SAW is capable of showing that your program works on all inputs, not just the ones it was tested on, and is capable of finding counterexamples when code doesn’t agree with its specification.
* **Scalable Security:** [Cryptol](/cryptol) and SAW automate much of the most time-consuming parts of formal verification, enabling the process to scale to complex systems.
* **Open Source Library:** You can access the code for SAW in our [open source](https://github.com/GaloisInc/saw-script) repository.

How Does it Work?
-----------------

Behind the scenes, SAW leverages symbolic execution to translate code into formal models. During this process it executes code on symbolic inputs, effectively unrolling loops, and translating the code into a circuit representation. Symbolic execution is well suited to verifying code with bounded loops such as cryptographic verification.

SAW is closely connected with [Cryptol](/cryptol), a domain-specific language Galois created for the high-level specification of cryptographic algorithms. The most common use of SAW is to prove equivalence between a Cryptol specification of an algorithm and a production implementation written in a language such as C or Java.

[**READ OUR DOCUMENTATION**](/saw/documentation/saw-tutorials-and-manual)

Impact
------

At Galois, we have used SAW primarily to verify implementations of cryptographic algorithms such as the [AES block cipher](http://en.wikipedia.org/wiki/Advanced_Encryption_Standard), the [Secure Hash Algorithm (SHA)](http://en.wikipedia.org/wiki/Secure_Hash_Algorithm), and [Elliptic Curve Digital Signature Algorithm (ECDSA)](http://en.wikipedia.org/wiki/Elliptic_Curve_Digital_Signature_Algorithm). We have used this to verify existing widely used libraries such as [libgcrypt](http://www.gnu.org/software/libgcrypt/) and [Bouncy Castle](https://www.bouncycastle.org/).

We also have used SAW in collaboration with Amazon to prove the correctness of the HMAC implementation in their [s2n](https://github.com/awslabs/s2n) implementation of the TLS protocol. You can read more about that work [here](https://www.galois.com/articles/verifying-s2n-hmac-with-saw).

More broadly, Cryptol and SAW have been used in national security, fintech, and cloud computing applications to keep citizens, systems, and data safe; secure financial transactions; and protect the privacy of millions of people across the globe. The high assurance approach they represent forms the backbone—both technologically and philosophically—of Galois’s larger effort to create trustworthiness in the most critical systems on the planet, and to maximize impact through sharing these powerful tools with the open source community.

Open Source
-----------

The R&D community, industry, and the public at large can benefit when tools like SAW are open sourced. In addition, open-source tools can themselves benefit from and be independently verified by a broad, diverse user community. With this in mind, Galois has developed SAW as an open source tool from the very beginning, and the tool is open for anyone to use and explore.

[**SAW SCRIPT REPO**](https://github.com/GaloisInc/saw-script)

[NextSAW Tutorials and Manual](/saw/documentation/saw-tutorials-and-manual)

Last updated 1 year ago

* [What is SAW?](#what-is-saw)
* [Core Features and Capabilities](#core-features-and-capabilities)
* [How Does it Work?](#how-does-it-work)
* [Impact](#impact)
* [Open Source](#open-source)
