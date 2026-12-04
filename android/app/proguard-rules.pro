# PDFBox references an optional JPEG-2000 decoder only for image rendering.
# PLand extracts text and never decodes those images, so R8 may omit the class.
-dontwarn com.gemalto.jp2.JP2Decoder
