import 'document_image_store_contract.dart';
import 'document_image_store_stub.dart'
    if (dart.library.io) 'document_image_store_io.dart'
    if (dart.library.js_interop) 'document_image_store_web.dart' as platform;

export 'document_image_store_contract.dart';

DocumentImageStore createDocumentImageStore() =>
    platform.createDocumentImageStore();
