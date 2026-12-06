# Performance: Before moving work off a thread, ask whether anything needs it yet

**Date**: 2026-12-05
**Lesson**: When a profile shows a step dominating a thread, first ask what the step's consumers need and when. Work nothing needs yet should not be moved to another thread; it should not be done until something asks for it.

**Why**: Queue 220 framed the image decode that showed in reddit's agent samples as work to move to another thread. The spec and the browsers frame it differently: an img's load event needs only "the image's width and height" (HTML update the image data, step 30), and the pixels are decoded when something draws them or img.decode() asks. Blink's DeferredImageDecoder feeds only a metadata decoder until a raster needs the pixels; Gecko's RasterImage fires the load event once its metadata decode has the size; WebKit's ImageLoader dispatches load with no decode. A headless browser almost never draws: most images' pixels are never needed at all.

**What Happened**: Lane imgdecode1 measured first, on the release console: a page of 200 images (JPEG, PNG, GIF) loaded in 1.23 s, and 1.21 s of that was the full RGBA decode at each fetch end on the agent thread (98.9% of the load's main-thread samples, under HTMLImageElement.ImageFetch.done). The same decodes held about 350 MB of pixels against 18.5 MB of encoded bytes. Moving that decode to a worker thread would have freed the agent thread, but it would have kept the 350 MB, kept the CPU spent, and still delayed the load event behind the worker. Reading only the header at fetch end (a new platform operation, decodeImageMetadata) removed the decode from the load entirely. Only img.decode() moved to a thread, because only decode() asks for pixels without a synchronous consumer.

**Fix**:
1. List what consumes the step's result, and when each needs it: here load/error and naturalWidth need the header, decode() needs pixels asynchronously, and canvas drawImage needs them synchronously.
2. Do at the event only what the event needs. Do the rest on demand: on another thread for asynchronous consumers, and synchronously for synchronous consumers (as Gecko decodes for a canvas draw).
3. When the cheap part is a front half of an existing algorithm (a decoder's header), build it from the same code and pin the two together. The agreement test (tests/platform/imgdecode1_metadata_test.zig) cuts every fixture at every length, damages every header byte, and compares the two operations' errors and sizes.

**Takeaway**: **A hot step in a profile is a question about its consumers before it is a threading problem: what nothing needs yet costs nothing if it waits.**
