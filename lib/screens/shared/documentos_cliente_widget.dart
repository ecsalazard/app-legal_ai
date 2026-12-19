import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../main.dart';

class DocumentosClienteWidget extends StatefulWidget {
  final String clienteId;
  final String? casoId;
  final String rolActual; // 'cliente' o 'abogado'

  const DocumentosClienteWidget({
    super.key,
    required this.clienteId,
    this.casoId,
    required this.rolActual,
  });

  @override
  State<DocumentosClienteWidget> createState() => _DocumentosClienteWidgetState();
}

class _DocumentosClienteWidgetState extends State<DocumentosClienteWidget> {
  bool _cargando = true;
  bool _subiendo = false;
  List<Map<String, dynamic>> _documentos = [];

  @override
  void initState() {
    super.initState();
    _cargarDocumentos();
  }

  Future<void> _cargarDocumentos() async {
    setState(() => _cargando = true);
    try {
      final res = await supabase
          .from('documentos_cliente')
          .select('*, casos_legales(titulo)')
          .eq('cliente_id', widget.clienteId)
          .order('creado_en', ascending: false);

      setState(() {
        _documentos = List<Map<String, dynamic>>.from(res);
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al cargar PDFs: $e')));
      }
    }
  }

  Future<void> _subirNuevoPdf() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (files.isEmpty) return;
      final file = files.first;
      final bytes = await file.xFile.readAsBytes();

      if (bytes == null) {
        throw Exception('No se pudo leer el contenido del archivo.');
      }

      if (bytes.lengthInBytes > 5 * 1024 * 1024) {
        throw Exception('El archivo PDF supera el límite permitido de 5 MB.');
      }

      setState(() => _subiendo = true);

      final userId = supabase.auth.currentUser!.id;
      final nombreLimpio = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final rutaStorage = '${widget.clienteId}/${DateTime.now().millisecondsSinceEpoch}_$nombreLimpio';

      // 1. Subir a Supabase Storage (Bucket privado)
      await supabase.storage.from('expedientes_documentos').uploadBinary(rutaStorage, bytes);

      // 2. Registrar metadatos en documentos_cliente
      await supabase.from('documentos_cliente').insert({
        'cliente_id': widget.clienteId,
        'caso_id': widget.casoId,
        'subido_por': userId,
        'rol_emisor': widget.rolActual,
        'nombre_archivo': file.name,
        'ruta_storage': rutaStorage,
        'tamano_bytes': bytes.lengthInBytes,
      });

      await _cargarDocumentos();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Documento PDF guardado en el expediente.'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al subir PDF: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _subiendo = false);
    }
  }

  Future<void> _abrirPdf(String rutaStorage) async {
    try {
      // Genera enlace firmado temporal válido por 1 hora
      final signedUrl = await supabase.storage
          .from('expedientes_documentos')
          .createSignedUrl(rutaStorage, 3600);

      final uri = Uri.parse(signedUrl);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw Exception('No se pudo abrir el visor de PDF.');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al abrir PDF: $e')));
      }
    }
  }

  Future<void> _eliminarPdf(Map<String, dynamic> doc) async {
    try {
      await supabase.storage.from('expedientes_documentos').remove([doc['ruta_storage']]);
      await supabase.from('documentos_cliente').delete().eq('id', doc['id']);
      await _cargarDocumentos();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Documento eliminado.'), backgroundColor: Colors.orange),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = supabase.auth.currentUser?.id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Mis Documentos', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            FilledButton.icon(
              onPressed: _subiendo ? null : _subirNuevoPdf,
              icon: _subiendo
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.upload_file, size: 18),
              label: Text(_subiendo ? 'Subiendo...' : 'Subir PDF'),
            ),
          ],
        ),
                const SizedBox(height: 10),
        if (widget.rolActual == 'cliente') ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amber.shade300),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: Colors.amber.shade900, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Importante: Adjunta únicamente documentos escaneados en formato PDF (máx. 5 MB), completamente nítidos y legibles. No serán válidos documentos borrosos, cortados o con reflejos.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.amber.shade900,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (_cargando)
          const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
        else if (_documentos.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(10)),
            child: const Text(
              'Aún no hay documentos PDF cargados en este expediente. Puedes subir cédula, contratos, recibos o escritos en formato PDF.',
              style: TextStyle(fontSize: 13, color: Colors.black54),
            ),
          )
        else
          ..._documentos.map((doc) {
            final kb = ((doc['tamano_bytes'] ?? 0) / 1024).toStringAsFixed(0);
            final fecha = (doc['creado_en'] ?? '').toString().split('T').first;
            final emisor = doc['rol_emisor'] == 'abogado' ? 'Abogado' : 'Cliente';
            final esPropio = doc['subido_por'] == userId;

            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.picture_as_pdf, color: Colors.red, size: 30),
                title: Text(doc['nombre_archivo'], style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text('Subido por $emisor · $fecha · $kb KB'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.open_in_new),
                      tooltip: 'Abrir / Descargar PDF',
                      onPressed: () => _abrirPdf(doc['ruta_storage']),
                    ),
                    if (esPropio)
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        tooltip: 'Eliminar',
                        onPressed: () => _eliminarPdf(doc),
                      ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
