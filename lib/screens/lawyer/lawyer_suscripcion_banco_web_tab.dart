import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/app_theme.dart';
import '../../main.dart';
import '../../utils/form_helpers.dart';

class LawyerSuscripcionBancoWebTab extends StatefulWidget {
  final Map<String, dynamic> perfilAbogado;
  final VoidCallback onActualizado;

  const LawyerSuscripcionBancoWebTab({
    super.key,
    required this.perfilAbogado,
    required this.onActualizado,
  });

  @override
  State<LawyerSuscripcionBancoWebTab> createState() => _LawyerSuscripcionBancoWebTabState();
}

class _LawyerSuscripcionBancoWebTabState extends State<LawyerSuscripcionBancoWebTab> {
  bool _cargando = true;
  bool _guardando = false;

  final _perfilPublicoCtrl = TextEditingController();
  final _formBancoKey = GlobalKey<FormState>();
  final _bancoCtrl = TextEditingController();
  final _docTitularCtrl = TextEditingController();
  final _telPagoMovilCtrl = TextEditingController();
  final _cuentaCtrl = TextEditingController();

  late Map<String, dynamic> _recaudosPdf;
  List<Map<String, dynamic>> _historialSuscripciones = [];

  // Configuración financiera y métodos activos de Iurix (sincronizados con Admin)
  double _montoMensual = 25.0;
  double _montoAnual = 240.0;
  String _modalidadPermitida = 'ambas';
  double _tasaBcv = 45.0;
  Map<String, String> _configPagos = {};
  List<String> _metodosHabilitados = ['pago_movil', 'transferencia_nacional', 'zelle'];

  @override
  void initState() {
    super.initState();
    _perfilPublicoCtrl.text = widget.perfilAbogado['especialidad_descripcion'] ?? '';
    _recaudosPdf = Map<String, dynamic>.from(widget.perfilAbogado['recaudos_pdf'] ?? {});

    final bancoMap = Map<String, dynamic>.from(widget.perfilAbogado['datos_bancarios'] ?? {});
    _bancoCtrl.text = bancoMap['banco'] ?? '';
    _docTitularCtrl.text = bancoMap['documento_titular'] ?? '';
    _telPagoMovilCtrl.text = bancoMap['telefono_pago_movil'] ?? '';
    _cuentaCtrl.text = bancoMap['numero_cuenta'] ?? '';

    _cargarSuscripcionesYConfig();
  }

  @override
  void dispose() {
    _perfilPublicoCtrl.dispose();
    _bancoCtrl.dispose();
    _docTitularCtrl.dispose();
    _telPagoMovilCtrl.dispose();
    _cuentaCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarSuscripcionesYConfig() async {
    setState(() => _cargando = true);
    try {
      final resSus = await supabase
          .from('suscripciones_abogados')
          .select()
          .eq('abogado_id', widget.perfilAbogado['id'])
          .order('creado_en', ascending: false);

      final resCfg = await supabase.from('configuracion_app').select();
      final Map<String, String> cfg = {};
      for (final item in (resCfg as List)) {
        cfg[item['clave'].toString()] = item['valor'].toString();
      }

      final List<String> activos = [];
      if ((cfg['metodo_pago_movil_activo'] ?? 'true') == 'true') activos.add('pago_movil');
      if ((cfg['metodo_transferencia_activo'] ?? 'true') == 'true') activos.add('transferencia_nacional');
      if ((cfg['metodo_zelle_activo'] ?? 'true') == 'true') activos.add('zelle');

      setState(() {
        _historialSuscripciones = List<Map<String, dynamic>>.from(resSus);
        _configPagos = cfg;
        _metodosHabilitados = activos;
        _montoMensual = double.tryParse(cfg['suscripcion_abogado_mensual_usd'] ?? '25') ?? 25.0;
        _montoAnual = double.tryParse(cfg['suscripcion_abogado_anual_usd'] ?? '240') ?? 240.0;
        _modalidadPermitida = cfg['suscripcion_modalidad_activa'] ?? 'ambas';
        _tasaBcv = double.tryParse(cfg['tasa_bcv_usd'] ?? '45') ?? 45.0;
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _subirRecaudoPdf(String claveCampo, {bool esEspecializacion = false}) async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
      if (files.isEmpty) return;

      final file = files.first;
      final bytes = await file.xFile.readAsBytes();
      if (bytes.lengthInBytes > 5 * 1024 * 1024) {
        throw Exception('El PDF supera el límite de 5 MB.');
      }

      setState(() => _guardando = true);
      final clean = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final ruta = '${widget.perfilAbogado['id']}/${claveCampo}_${DateTime.now().millisecondsSinceEpoch}_$clean';

      await supabase.storage.from('recaudos_abogados').uploadBinary(ruta, bytes);

      final nuevosRecaudos = Map<String, dynamic>.from(_recaudosPdf);
      if (esEspecializacion) {
        final listaEsp = List<String>.from(nuevosRecaudos['especializaciones'] ?? []);
        listaEsp.add(ruta);
        nuevosRecaudos['especializaciones'] = listaEsp;
      } else {
        nuevosRecaudos[claveCampo] = ruta;
      }

      await supabase.from('abogados').update({'recaudos_pdf': nuevosRecaudos}).eq('id', widget.perfilAbogado['id']);

      setState(() {
        _recaudosPdf = nuevosRecaudos;
        _guardando = false;
      });
      widget.onActualizado();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Recaudo PDF cargado correctamente.'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _guardando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al subir PDF: $e'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _guardarPerfilYDatosBancarios() async {
    if (!_formBancoKey.currentState!.validate()) return;
    setState(() => _guardando = true);
    try {
      await supabase.from('abogados').update({
        'especialidad_descripcion': _perfilPublicoCtrl.text.trim(),
        'datos_bancarios': {
          'banco': _bancoCtrl.text.trim(),
          'documento_titular': _docTitularCtrl.text.trim(),
          'telefono_pago_movil': _telPagoMovilCtrl.text.trim(),
          'numero_cuenta': _cuentaCtrl.text.trim(),
        },
      }).eq('id', widget.perfilAbogado['id']);

      widget.onActualizado();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Perfil público y datos bancarios guardados.'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _abrirFormularioPagoSuscripcion() {
    if (_metodosHabilitados.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Actualmente no hay métodos de pago activos. Contacta a soporte administrativo.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    String modalidad = _modalidadPermitida == 'anual' ? 'anual' : 'mensual';
    String metodo = _metodosHabilitados.first;
    final bancoEmisorCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    final formPagoKey = GlobalKey<FormState>();

    String etiquetaMetodo(String m) {
      if (m == 'pago_movil') return 'Pago Móvil (Bs.)';
      if (m == 'transferencia_nacional') return 'Transferencia Bancaria (Bs.)';
      return 'Zelle (USD)';
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final montoUsd = modalidad == 'anual' ? _montoAnual : _montoMensual;
          final esBolivares = metodo == 'pago_movil' || metodo == 'transferencia_nacional';
          final montoBs = (montoUsd * _tasaBcv).toStringAsFixed(2);

          String datosReceptor = _configPagos['datos_pago_movil'] ?? '';
          if (metodo == 'transferencia_nacional') {
            datosReceptor = _configPagos['datos_transferencia_nacional'] ?? _configPagos['datos_transferencia'] ?? '';
          }
          if (metodo == 'zelle') {
            datosReceptor = _configPagos['datos_zelle'] ?? '';
          }

          return AlertDialog(
            title: const Text('Reportar Pago de Suscripción'),
            content: SizedBox(
              width: 500,
              child: Form(
                key: formPagoKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_modalidadPermitida == 'ambas')
                        Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              label: Text('Plan Mensual · USD $_montoMensual'),
                              selected: modalidad == 'mensual',
                              onSelected: (_) => setModalState(() => modalidad = 'mensual'),
                            ),
                            ChoiceChip(
                              label: Text('Plan Anual · USD $_montoAnual'),
                              selected: modalidad == 'anual',
                              onSelected: (_) => setModalState(() => modalidad = 'anual'),
                            ),
                          ],
                        ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: metodo,
                        decoration: const InputDecoration(labelText: 'Método de Pago Disponible'),
                        items: _metodosHabilitados
                            .map((m) => DropdownMenuItem<String>(value: m, child: Text(etiquetaMetodo(m))))
                            .toList(),
                        onChanged: (v) => setModalState(() => metodo = v ?? _metodosHabilitados.first),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              esBolivares
                                  ? 'Monto a transferir: Bs. $montoBs (Tasa BCV: $_tasaBcv)'
                                  : 'Monto a transferir: USD ${montoUsd.toStringAsFixed(2)}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            if (datosReceptor.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              SelectableText(datosReceptor, style: const TextStyle(fontSize: 13)),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: bancoEmisorCtrl,
                        decoration: const InputDecoration(labelText: 'Banco Emisor / Titular Zelle *'),
                        validator: (v) => v == null || v.trim().isEmpty ? 'Indica el banco o titular' : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: refCtrl,
                        decoration: const InputDecoration(labelText: 'Número de Referencia *'),
                        validator: (v) => v == null || v.trim().length < 4 ? 'Ingresa una referencia válida' : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
              FilledButton(
                onPressed: () async {
                  if (!formPagoKey.currentState!.validate()) return;
                  final nombreMetodo = metodo == 'pago_movil'
                      ? 'Pago Móvil'
                      : (metodo == 'transferencia_nacional' ? 'Transferencia Bancaria' : 'Zelle');

                  await supabase.from('suscripciones_abogados').insert({
                    'abogado_id': widget.perfilAbogado['id'],
                    'usuario_id': supabase.auth.currentUser!.id,
                    'modalidad': modalidad,
                    'monto_usd': montoUsd,
                    'metodo_pago': '$nombreMetodo (${bancoEmisorCtrl.text.trim()})',
                    'referencia': refCtrl.text.trim(),
                    'estado': 'pendiente',
                  });

                  if (mounted) {
                    Navigator.pop(ctx);
                    _cargarSuscripcionesYConfig();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Pago reportado correctamente.'), backgroundColor: Colors.green),
                    );
                  }
                },
                child: const Text('Confirmar Reporte de Pago'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _solicitarVerificacionFinal() async {
    await supabase.from('abogados').update({
      'estado_verificacion': 'pendiente',
    }).eq('id', widget.perfilAbogado['id']);

    widget.onActualizado();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('¡Solicitud enviada! El administrador revisará tus recaudos y pago para activar tu perfil.'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return const SizedBox.shrink();
    if (_cargando) return const Center(child: CircularProgressIndicator());

    final tienePerfil = _perfilPublicoCtrl.text.trim().length >= 20;
    final tieneCedula = _recaudosPdf['cedula'] != null;
    final tieneInpre = _recaudosPdf['inpre'] != null;
    final tieneTitulo = _recaudosPdf['titulo_fondo_negro'] != null;
    final tieneBanco = _bancoCtrl.text.trim().isNotEmpty && _cuentaCtrl.text.trim().length >= 10;
    final tienePago = _historialSuscripciones.isNotEmpty;

    final todoCompleto = tienePerfil && tieneCedula && tieneInpre && tieneTitulo && tieneBanco && tienePago;
    final yaAprobado = widget.perfilAbogado['activo'] == true && widget.perfilAbogado['estado_verificacion'] == 'aprobado';
    final cantEspecializaciones = (_recaudosPdf['especializaciones'] as List? ?? []).length;

    return RefreshIndicator(
      onRefresh: _cargarSuscripcionesYConfig,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: yaAprobado ? Colors.green.shade50 : Colors.amber.shade50,
            margin: const EdgeInsets.only(bottom: 16),
            child: ListTile(
              leading: Icon(
                yaAprobado ? Icons.verified : Icons.pending_actions,
                color: yaAprobado ? Colors.green.shade800 : Colors.amber.shade900,
              ),
              title: Text(
                yaAprobado ? 'Perfil Activo y Verificado en Iurix' : 'Checklist de Activación de Perfil',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                yaAprobado
                    ? 'Tu ficha ya es visible para los clientes. Aquí puedes actualizar tus datos bancarios o reportar renovaciones.'
                    : 'Completa los 3 bloques de esta pantalla para habilitar el botón de solicitud de activación.',
              ),
            ),
          ),

          const Text('1. Recaudos Legales (PDF Escaneado y Nítido)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(tieneCedula ? Icons.check_circle : Icons.picture_as_pdf, color: tieneCedula ? Colors.green : Colors.red),
                  title: const Text('Cédula de Identidad *'),
                  subtitle: Text(tieneCedula ? 'Documento cargado' : 'Pendiente por adjuntar (PDF máx. 5 MB)'),
                  trailing: OutlinedButton(onPressed: _guardando ? null : () => _subirRecaudoPdf('cedula'), child: Text(tieneCedula ? 'Reemplazar' : 'Subir PDF')),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(tieneInpre ? Icons.check_circle : Icons.picture_as_pdf, color: tieneInpre ? Colors.green : Colors.red),
                  title: const Text('Carnet o Constancia INPREABOGADO Vigente *'),
                  subtitle: Text(tieneInpre ? 'Documento cargado' : 'Pendiente por adjuntar (PDF máx. 5 MB)'),
                  trailing: OutlinedButton(onPressed: _guardando ? null : () => _subirRecaudoPdf('inpre'), child: Text(tieneInpre ? 'Reemplazar' : 'Subir PDF')),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(tieneTitulo ? Icons.check_circle : Icons.picture_as_pdf, color: tieneTitulo ? Colors.green : Colors.red),
                  title: const Text('Título de Abogado (Fondo Negro) *'),
                  subtitle: Text(tieneTitulo ? 'Documento cargado' : 'Pendiente por adjuntar (PDF máx. 5 MB)'),
                  trailing: OutlinedButton(onPressed: _guardando ? null : () => _subirRecaudoPdf('titulo_fondo_negro'), child: Text(tieneTitulo ? 'Reemplazar' : 'Subir PDF')),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.school, color: AppColors.primario),
                  title: Text('Títulos de Especialización / Postgrado ($cantEspecializaciones adjuntos)'),
                  subtitle: const Text('Opcional · Puedes agregar uno o varios PDF'),
                  trailing: OutlinedButton(onPressed: _guardando ? null : () => _subirRecaudoPdf('especializacion', esEspecializacion: true), child: const Text('Agregar PDF')),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          const Text('2. Perfil Público y Datos Bancarios de Cobro', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formBancoKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      controller: _perfilPublicoCtrl,
                      maxLines: 3,
                      maxLength: 300,
                      decoration: const InputDecoration(
                        labelText: 'Resumen de Perfil Público para Clientes (Mín. 20 / Máx. 300 caracteres) *',
                        alignLabelWithHint: true,
                      ),
                      validator: (v) => v == null || v.trim().length < 20 ? 'Escribe al menos 20 caracteres' : null,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _bancoCtrl,
                            decoration: const InputDecoration(labelText: 'Banco Receptor *'),
                            validator: (v) => v == null || v.trim().isEmpty ? 'Requerido' : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _docTitularCtrl,
                            decoration: const InputDecoration(labelText: 'Cédula / RIF del Titular *'),
                            validator: (v) => v == null || v.trim().isEmpty ? 'Requerido' : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _telPagoMovilCtrl,
                            decoration: const InputDecoration(labelText: 'Teléfono Pago Móvil *'),
                            validator: FormValidators.validarTelefono,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _cuentaCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            decoration: const InputDecoration(labelText: 'Número de Cuenta (20 dígitos) *'),
                            validator: (v) => v == null || v.trim().length < 10 ? 'Requerido' : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.icon(
                        onPressed: _guardando ? null : _guardarPerfilYDatosBancarios,
                        icon: const Icon(Icons.save),
                        label: const Text('Guardar Perfil y Datos Bancarios'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('3. Reporte de Pago de Suscripción *', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              FilledButton.icon(
                onPressed: _abrirFormularioPagoSuscripcion,
                icon: const Icon(Icons.payments),
                label: const Text('Reportar Pago'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_historialSuscripciones.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Aún no has reportado el pago de tu suscripción.'),
              ),
            )
          else
            ..._historialSuscripciones.map((s) {
              final est = s['estado'] ?? 'pendiente';
              final fecha = (s['creado_en'] ?? '').toString().split('T').first;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    est == 'aprobado' ? Icons.verified : Icons.pending,
                    color: est == 'aprobado' ? Colors.green : Colors.orange,
                  ),
                  title: Text('Plan ${s['modalidad'].toString().toUpperCase()} · USD ${s['monto_usd']}'),
                  subtitle: Text('${s['metodo_pago']} · Ref: ${s['referencia']} · $fecha'),
                  trailing: Chip(label: Text(est.toString().toUpperCase(), style: const TextStyle(fontSize: 11))),
                ),
              );
            }),

          if (!yaAprobado) ...[
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.green.shade700),
                onPressed: todoCompleto ? _solicitarVerificacionFinal : null,
                icon: const Icon(Icons.verified_user),
                label: Text(
                  todoCompleto
                      ? 'Solicitar Verificación y Activación de Perfil'
                      : 'Completa los 3 pasos anteriores para activar este botón',
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }
}
