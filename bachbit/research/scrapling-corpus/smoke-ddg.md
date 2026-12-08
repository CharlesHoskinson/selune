DuckDuckGo

All RegionsArgentinaAustraliaAustriaBelgium (fr)Belgium (nl)BrazilBulgariaCanada (en)Canada (fr)CataloniaChileChinaColombiaCroatiaCzech RepublicDenmarkEstoniaFinlandFranceGermanyGreeceHong KongHungaryIcelandIndia (en)Indonesia (en)IrelandIsrael (en)ItalyJapanKoreaLatviaLithuaniaMalaysia (en)MexicoNetherlandsNew ZealandNorwayPakistan (en)PeruPhilippines (en)PolandPortugalRomaniaRussiaSaudi ArabiaSingaporeSlovakiaSloveniaSouth AfricaSpain (ca)Spain (es)SwedenSwitzerland (de)Switzerland (fr)TaiwanThailand (en)TurkeyUS (English)US (Spanish)UkraineUnited KingdomVietnam (en)Any TimePast DayPast WeekPast MonthPast Year

|  |  |
| --- | --- |
|  |  |



|  |  |
| --- | --- |
| 1. | [Making Audio Plugins Part 18: PolyBLEP Oscillator - Martin Finke](//duckduckgo.com/l/?uddg=https%3A%2F%2Fwww.martin%2Dfinke.de%2Farticles%2Faudio%2Dplugins%2D018%2Dpolyblep%2Doscillator%2F&rut=3907ac6548de7267348640919c9feae5fa6cd3dc932a761d9eea3df9b86c2cda) |
|  | Making Audio Plugins Part 18: **PolyBLEP** **Oscillator** Let's create an **oscillator** with much less **aliasing**! This is an optional improvement, you don't have to do it. Our SpaceBass synth will work the same as before, but it will sound much better in higher octaves. Analyzing the Spectrum I'd like to introduce a very good free plugin: Voxengo SPAN. |
|  | www.martin-finke.de/articles/audio-plugins-018-polyblep-oscillator/ |
|  |  |
| 2. | [BLEP, MinBLEP, PolyBLEP: How Soft Synths Hide Their Aliasing](//duckduckgo.com/l/?uddg=https%3A%2F%2Ftonalux.org%2Fblog%2Fblep%2Dminblep%2Dpolyblep%2Dantialiased%2Doscillators&rut=08390977659eaf3ebd576e4c1412a4b0b4bfed8da683fcc69bfd8004f772ffd5) |
|  | The **aliasing** rejection is not as good as a long MinBLEP, you still get measurable **aliasing** above about 8 kHz at high **oscillator** pitches, but for the CPU budget it is an outstanding deal. Vital, Surge, and many indie synths use **PolyBLEP** for their basic shapes. What This Means for Other Waveforms Square waves are two BLEPs per cycle (one up, one ... |
|  | tonalux.org/blog/blep-minblep-polyblep-antialiased-oscillators |
|  |  |
| 3. | [Bandlimited Oscillators - How BLEP and PolyBLEP Algorithms Prevent ...](//duckduckgo.com/l/?uddg=https%3A%2F%2Ftonalux.org%2Fblog%2Fbandlimited%2Doscillators%2Dblep%2Dpolyblep%2Dalgorithms&rut=a51f9206ad2486229ef47cce1c8cc2268c8e8ad93b46f6e5b5cb50a8f56f24f9) |
|  | Digital **oscillators** face a fundamental problem - sharp transitions in square and sawtooth waves create **aliasing** artifacts that sound like digital noise. Modern synthesizers solve this with sophisticated algorithms called BLEP and **PolyBLEP** that smooth out discontinuities mathematically. |
|  | tonalux.org/blog/bandlimited-oscillators-blep-polyblep-algorithms |
|  |  |
| 4. | [Polybleps for variable wavetypes : r/DSP - Reddit](//duckduckgo.com/l/?uddg=https%3A%2F%2Fwww.reddit.com%2Fr%2FDSP%2Fcomments%2F13q85re%2Fpolybleps_for_variable_wavetypes%2F&rut=ae4fa39edda800e3a6ebce883b35cbc8dd24a3ccab2261b8b031668630504dd7) |
|  | **Polybleps** for variable wavetypes Hi so I'm currently working on designing a digital **oscillator** and have been struggling with **aliasing** issues when producing basic wave types like square and Sawtooth. I understand I need to use a **polyBlep** function to reduce unwanted harmonics but have not done alot of research into them. |
|  | www.reddit.com/r/DSP/comments/13q85re/polybleps\_for\_variable\_wavetypes/ |
|  |  |
| 5. | [[DSP] Implement PolyBLEP Triangle Waveform Anti-Aliasing #3](//duckduckgo.com/l/?uddg=https%3A%2F%2Fgithub.com%2Flucasrafaldini%2F108%2DSynth%2Fissues%2F3&rut=77ee42529982568d03d9bf4ffc63323d0765f2a91b486918e288536691afecbe) |
|  | The current **oscillator** implementation in src/**dsp**/PolyBLEPOsc.h uses an integrated square wave for triangles. We would love to have a dedicated direct **PolyBLEP** or PolyBLAMP residual correction algorithm for the triangle waveform to achieve pristine harmonic purity without high-frequency phase distortion. |
|  | github.com/lucasrafaldini/108-Synth/issues/3 |
|  |  |
| 6. | [bbx\_dsp::polyblep - Rust](//duckduckgo.com/l/?uddg=https%3A%2F%2Fdocs.bbx%2Daudio.com%2Fapi%2Fbbx_dsp%2Fpolyblep%2Findex.html&rut=9599c454f8f14dfa28d55f9565410b87a502cdbf0fce9108d3ed879c193e24d6) |
|  | **PolyBLEP** and PolyBLAMP **anti-aliasing** for band-limited waveform generation. This module provides polynomial corrections to eliminate **aliasing** artifacts from discontinuous waveforms (sawtooth, square, pulse) and slope discontinuities (triangle). |
|  | docs.bbx-audio.com/api/bbx\_dsp/polyblep/index.html |
|  |  |
| 7. | [Oscillator antialiasing (BLEP, polyBLEP, oversampling ,...) - DSP and ...](//duckduckgo.com/l/?uddg=https%3A%2F%2Fwww.kvraudio.com%2Fforum%2Fviewtopic.php%3Ft%3D437116&rut=fc787b4f8f5dd6e122171e8818ca4a94a8e0741492e01210ee3017ea811440b8) |
|  | (1) So the first general question would be what **antialiasing** method or **oscillator** algorithm you would recommend for saw waves. BLEP, **polyBLEP**, with or without oversampling, what factor and so on. (2) My current implementation integrates a square signal to create a triangle wave. |
|  | www.kvraudio.com/forum/viewtopic.php?t=437116 |
|  |  |
| 8. | [GitHub - martinfinke/PolyBLEP: PolyBLEP Oscillator · GitHub](//duckduckgo.com/l/?uddg=https%3A%2F%2Fgithub.com%2Fmartinfinke%2FPolyBLEP&rut=c9d6715b198be5f324be222aabd4381b61c7d8f1c0456e3e1d8dc8fcf2f7fcd1) |
|  | **PolyBLEP** **Oscillator** C++ port of the **PolyBLEP** **oscillator** by Tale. Includes a wrapper (PolyBLEPStk) to use the **oscillator** with components from The Synthesis Toolkit. To use it with JUCE, install the stk\_module. |
|  | github.com/martinfinke/PolyBLEP |
|  |  |
| 9. | [PolyBLEP: two samples that fix oscillator aliasing](//duckduckgo.com/l/?uddg=https%3A%2F%2Ffkkarakurt.com%2Fwriting%2Fpolyblep%2Doscillator%2Daliasing%2Din%2Dc&rut=a4beb49826d02d872eb0ce7dd53dc39b586110f50e36a1ae59b0c543e388332b) |
|  | Home Writing **PolyBLEP**: two samples that fix **oscillator** **aliasing** **PolyBLEP**: two samples that fix **oscillator** **aliasing** 9 September 2026 · 8 min read Audio **DSP** Demoscene Systems Programming Abstract |
|  | fkkarakurt.com/writing/polyblep-oscillator-aliasing-in-c |
|  |  |
| 10. | [PolyBLEP :: mathr](//duckduckgo.com/l/?uddg=https%3A%2F%2Fmathr.co.uk%2Fweb%2Fpolyblep.html&rut=26f985f69aac454ed08562879426e03b6a2508b9d86c987f4659636bab6db6aa) |
|  | An **anti-aliasing** method for waveform step discontinuities, using polynomial bandlimited step function. |
|  | mathr.co.uk/web/polyblep.html |
|  |  |
|  | |

![](//duckduckgo.com/t/sl_l)