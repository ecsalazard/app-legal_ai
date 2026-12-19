import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/app_theme.dart';
import '../../main.dart';
import '../../utils/form_helpers.dart';

class RegistroAbogadoWebScreen extends StatefulWidget {
  const RegistroAbogadoWebScreen({super.key});

  @override
  State<RegistroAbogadoWebScreen> createState() => _RegistroAbogadoWebScreenState();
}

class _RegistroAbogadoWebScreenState extends State<RegistroAbogadoWebScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _cargandoCatalogos = true;
  bool _registrando = false;

  List<Map<String, dynamic>> _ramasActivas = [];
  String? _categoriaInicialId;
  double _tarifaInicial = 50.0;

  final _nombreCtrl = TextEditingController();
  final _apellidoCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _telefonoCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _inpreCtrl = TextEditingController();
  final _anosExpCtrl = TextEditingController(text: '2');
  final _perfilPublicoCtrl = TextEditingController();

  String _estadoVenezuela = 'Distrito Capital';
  final Set<String> _ramasSeleccionadas = {};

  @override
  void initState() {
    super.initState();
    _cargarCatalogos();
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _apellidoCtrl.dispose();
    _emailCtrl.dispose();
    _telefonoCtrl.dispose();
    _passwordCtrl.dispose();
    _inpreCtrl.dispose();
    _anosExpCtrl.dispose();
    _perfilPublicoCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarCatalogos() async {
    try {
      final resRamas = await supabase.from('ramas_derecho').select().eq('activa', true).order('nombre');
      final resCat = await supabase.from('categorias_asesoria').select().order('precio_minimo').limit(1);

      final cats = List<Map<String, dynamic>>.from(resCat);
      setState(() {
        _ramasActivas = List<Map<String, dynamic>>.from(resRamas);
        if (cats.isNotEmpty) {
          _categoriaInicialId = cats.first['id'];
          _tarifaInicial = double.tryParse(cats.first['precio_minimo'].toString()) ?? 50.0;
        }
        _cargandoCatalogos = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargandoCatalogos = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al cargar catálogos: $e')));
      }
    }
  }

  String _formatearErrorLegible(Object e) {
    final msg = e.toString().toLowerCase();
    if (msg.contains('abogados_numero_inpre_unique') || msg.contains('numero_inpre')) {
      return 'El número de INPREABOGADO ingresado ya se encuentra registrado en el sistema.';
    }
    if (msg.contains('user already registered') || msg.contains('already exists')) {
      return 'Este correo electrónico ya está registrado. Inicia sesión para continuar tu proceso.';
    }
    return 'No se pudo completar el registro: $e';
  }

  Future<void> _crearCuentaAbogado() async {
    if (!_formKey.currentState!.validate()) return;

    if (_ramasSeleccionadas.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona al menos una especialidad jurídica.'), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _registrando = true);
    bool sesionCreadaEnEstePaso = false;

    try {
      final nombreCompleto = '${_nombreCtrl.text.trim()} ${_apellidoCtrl.text.trim()}';
      final email = _emailCtrl.text.trim().toLowerCase();
      final telefono = _telefonoCtrl.text.trim().replaceAll(RegExp(r'[\s\-()]'), '');

      // 1. Verificar antes si el INPRE ya existe para evitar crear usuarios huérfanos
      final inpreExistente = await supabase
          .from('abogados')
          .select('id')
          .eq('numero_inpre', _inpreCtrl.text.trim())
          .maybeSingle();
      if (inpreExistente != null) {
        throw Exception('numero_inpre');
      }

      // 2. Crear cuenta en Auth enviando rol: 'abogado' desde el primer instante
      final authRes = await supabase.auth.signUp(
        email: email,
        password: _passwordCtrl.text.trim(),
        data: {
          'nombre_completo': nombreCompleto,
          'telefono': telefono,
          'rol': 'abogado',
        },
      );

      if (authRes.user == null) {
        throw Exception('No se pudo crear la cuenta.');
      }

      sesionCreadaEnEstePaso = true;
      final userId = authRes.user!.id;

      // 3. Registrar ficha pendiente y especialidades
      await supabase.rpc('registrar_postulacion_abogado', params: {
        'p_usuario_id': userId,
        'p_nombre_completo': nombreCompleto,
        'p_email': email,
        'p_telefono': telefono,
        'p_numero_inpre': _inpreCtrl.text.trim(),
        'p_estado_venezuela': _estadoVenezuela,
        'p_anos_experiencia': int.tryParse(_anosExpCtrl.text.trim()) ?? 2,
        'p_categoria_id': _categoriaInicialId,
        'p_tarifa': _tarifaInicial,
        'p_descripcion': _perfilPublicoCtrl.text.trim(),
        'p_ramas_ids': _ramasSeleccionadas.toList(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('¡Cuenta de abogado creada! Ahora ve a la pestaña "Suscripción" para cargar tus PDFs y activar tu perfil.'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 5),
          ),
        );
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } catch (e) {
      if (sesionCreadaEnEstePaso) {
        await supabase.auth.signOut();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_formatearErrorLegible(e)), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _registrando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) {
      return Scaffold(
        appBar: AppBar(title: const Text('Registro de Abogados')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('El registro de abogados está disponible exclusivamente en nuestro portal web.'),
          ),
        ),
      );
    }

    if (_cargandoCatalogos) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Iurix · Registro de Abogados'),
        backgroundColor: AppColors.primario,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.primario.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Paso 1 de 2: Crea tu cuenta básica de acceso. Una vez dentro de tu portal web podrás cargar tus recaudos PDF, datos bancarios y reportar tu suscripción para activar tu perfil público.',
                      style: TextStyle(fontSize: 13.5, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _nombreCtrl,
                          decoration: const InputDecoration(labelText: 'Nombre *'),
                          validator: (v) => v == null || v.trim().length < 2 ? 'Ingresa tu nombre' : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _apellidoCtrl,
                          decoration: const InputDecoration(labelText: 'Apellido *'),
                          validator: (v) => v == null || v.trim().length < 2 ? 'Ingresa tu apellido' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(labelText: 'Correo Personal / Profesional *'),
                          validator: FormValidators.validarEmail,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _telefonoCtrl,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s\-()]'))],
                          decoration: const InputDecoration(labelText: 'Teléfono Móvil *'),
                          validator: FormValidators.validarTelefono,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CampoPasswordOjito(
                    controller: _passwordCtrl,
                    labelText: 'Crea tu Contraseña de Acceso *',
                    maxLength: 64,
                    helperText: FormValidators.leyendaPassword,
                    helperMaxLines: 3,
                    validator: FormValidators.validarPassword,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _inpreCtrl,
                          decoration: const InputDecoration(labelText: 'N° INPREABOGADO Vigente *'),
                          validator: (v) => v == null || v.trim().length < 3 ? 'Ingresa tu número INPRE' : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _anosExpCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(
                            labelText: 'Años de Experiencia *',
                            helperText: 'El administrador asignará tu categoría según tu experiencia',
                            helperMaxLines: 2,
                          ),
                          validator: (v) => v == null || v.isEmpty ? 'Requerido' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    value: _estadoVenezuela,
                    decoration: const InputDecoration(
                      labelText: 'Estado donde resides / ejerces *',
                      prefixIcon: Icon(Icons.location_on_outlined),
                    ),
                    items: FormValidators.estadosVenezuela
                        .map((est) => DropdownMenuItem<String>(value: est, child: Text(est)))
                        .toList(),
                    onChanged: (val) => setState(() => _estadoVenezuela = val ?? 'Distrito Capital'),
                  ),
                  const SizedBox(height: 14),
                  const Text('Especialidades Jurídicas (Selecciona 1 o más) *', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _ramasActivas.map((r) {
                      final rId = r['id'].toString();
                      final sel = _ramasSeleccionadas.contains(rId);
                      return FilterChip(
                        label: Text(r['nombre']),
                        selected: sel,
                        onSelected: (v) => setState(() => v ? _ramasSeleccionadas.add(rId) : _ramasSeleccionadas.remove(rId)),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _perfilPublicoCtrl,
                    maxLines: 3,
                    maxLength: 300,
                    decoration: const InputDecoration(
                      labelText: 'Perfil Público para Clientes (Opcional ahora · Máx. 300 caracteres)',
                      hintText: 'Puedes completarlo ahora o dentro de tu portal web antes de solicitar activación...',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: _registrando ? null : _crearCuentaAbogado,
                      icon: _registrando
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.person_add),
                      label: Text(_registrando ? 'Creando Cuenta...' : 'Registrar Cuenta de Abogado'),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
