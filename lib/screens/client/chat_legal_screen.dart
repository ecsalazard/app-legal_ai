import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'contratar_asesoria_screen.dart';
import '../../config/app_theme.dart';
import '../../main.dart';

class ChatLegalScreen extends StatefulWidget {
  final String casoId;
  const ChatLegalScreen({super.key, required this.casoId});

  @override
  State<ChatLegalScreen> createState() => _ChatLegalScreenState();
}

class _ChatLegalScreenState extends State<ChatLegalScreen> {
  bool _cargando = true;
  bool _enviando = false;
  bool _aceptandoDisclaimer = false;
  Map<String, dynamic>? _caso;
  List<Map<String, dynamic>> _mensajes = [];

  final _mensajeCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  static const String _textoAvisoLegal =
      'Esta herramienta utiliza Inteligencia Artificial con fines exclusivamente informativos y orientativos, basándose en la legislación vigente de la República Bolivariana de Venezuela. '
      'Las respuestas generadas no constituyen un dictamen jurídico definitivo, no sustituyen el criterio profesional ni establecen una relación abogado-cliente. '
      'Para la evaluación formal de documentos o representación legal, deberás agendar una sesión personalizada con uno de nuestros abogados colegiados.';

  @override
  void initState() {
    super.initState();
    _cargarCasoYMensajes();
  }

  @override
  void dispose() {
    _mensajeCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarCasoYMensajes() async {
    try {
      final resCaso = await supabase
          .from('casos_legales')
          .select('*, ramas_derecho(nombre)')
          .eq('id', widget.casoId)
          .single();

      final resMensajes = await supabase
          .from('mensajes_ia')
          .select()
          .eq('caso_id', widget.casoId)
          .order('creado_en', ascending: true);

      if (mounted) {
        setState(() {
          _caso = resCaso;
          _mensajes = List<Map<String, dynamic>>.from(resMensajes);
          _cargando = false;
        });
        _bajarScroll();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _aceptarDisclaimer() async {
    setState(() => _aceptandoDisclaimer = true);
    try {
      final ahora = DateTime.now().toIso8601String();
      await supabase
          .from('casos_legales')
          .update({'disclaimer_aceptado_en': ahora})
          .eq('id', widget.casoId);

      if (mounted) {
        setState(() {
          _caso!['disclaimer_aceptado_en'] = ahora;
          _aceptandoDisclaimer = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _aceptandoDisclaimer = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  void _bajarScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _enviarPregunta() async {
    final texto = _mensajeCtrl.text.trim();
    if (texto.isEmpty || _enviando || _caso == null) return;

    final realizadas = _caso!['preguntas_realizadas'] as int;
    final maximo = _caso!['max_preguntas_gratis'] as int;
    if (realizadas >= maximo) return;

    setState(() {
      _enviando = true;
      _mensajeCtrl.clear();
      _mensajes.add({'emisor': 'usuario', 'contenido': texto});
    });
    _bajarScroll();

    try {
      await supabase.from('mensajes_ia').insert({
        'caso_id': widget.casoId,
        'emisor': 'usuario',
        'contenido': texto,
      });

      final response = await supabase.functions.invoke(
        'legal-ai-chat',
        body: {
          'caso_id': widget.casoId,
          'pregunta': texto,
        },
      );

      if (response.status != 200) {
        throw Exception(response.data?['error'] ?? 'Error al consultar la IA');
      }

      await _cargarCasoYMensajes();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo procesar la consulta: $e'), backgroundColor: Colors.red),
        );
        await _cargarCasoYMensajes();
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Widget _construirPantallaDisclaimer() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Card(
            elevation: 3,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(28.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.primario.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.gavel, size: 42, color: Color(0xFF1B365D)),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Aviso Legal Importante',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.amber.shade300),
                    ),
                    child: const Text(
                      _textoAvisoLegal,
                      style: TextStyle(fontSize: 14, height: 1.5, color: Colors.black87),
                      textAlign: TextAlign.justify,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: _aceptandoDisclaimer ? null : _aceptarDisclaimer,
                      icon: const Icon(Icons.check_circle_outline),
                      label: Text(
                        _aceptandoDisclaimer ? 'Registrando...' : 'He leído y acepto continuar',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando || _caso == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final disclaimerAceptado = _caso!['disclaimer_aceptado_en'] != null;
    final realizadas = _caso!['preguntas_realizadas'] as int;
    final maximo = _caso!['max_preguntas_gratis'] as int;
    final restantes = (maximo - realizadas).clamp(0, maximo);
    final limiteAlcanzado = restantes == 0;
    final ramaNombre = _caso!['ramas_derecho']?['nombre'];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_caso!['titulo'] ?? 'Consulta Legal IA', style: const TextStyle(fontSize: 16)),
            Text(
              ramaNombre != null ? 'Rama detectada: $ramaNombre' : 'Asistente Jurídico Venezuela',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        backgroundColor: AppColors.primario,
        foregroundColor: Colors.white,
      ),
      body: !disclaimerAceptado && realizadas == 0
          ? _construirPantallaDisclaimer()
          : Column(
              children: [
                // Barra superior de contador de preguntas gratuitas
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  color: limiteAlcanzado ? Colors.orange.shade100 : Colors.blue.shade50,
                  child: Row(
                    children: [
                      Icon(
                        limiteAlcanzado ? Icons.lock_clock : Icons.auto_awesome,
                        size: 18,
                        color: limiteAlcanzado ? Colors.orange.shade900 : AppColors.primario,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          limiteAlcanzado
                              ? 'Has completado tus $maximo consultas orientativas gratuitas.'
                              : 'Te quedan $restantes de $maximo preguntas gratuitas en este proceso.',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: limiteAlcanzado ? Colors.orange.shade900 : AppColors.primario,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Área de mensajes del chat
                Expanded(
                  child: _mensajes.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24.0),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.balance, size: 54, color: Color(0xFF1B365D)),
                                const SizedBox(height: 12),
                                const Text(
                                  'Cuéntame tu situación legal con tus propias palabras',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'No necesitas usar términos técnicos. Te orientaré citando los artículos aplicables de las leyes venezolanas.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.grey.shade700),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollCtrl,
                          padding: const EdgeInsets.all(16),
                          itemCount: _mensajes.length + (_enviando ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (_enviando && index == _mensajes.length) {
                              return const Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding: EdgeInsets.symmetric(vertical: 8),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                                      SizedBox(width: 10),
                                      Text('Analizando artículos y leyes venezolanas...'),
                                    ],
                                  ),
                                ),
                              );
                            }

                            final msg = _mensajes[index];
                            final esUsuario = msg['emisor'] == 'usuario';

                            return Align(
                              alignment: esUsuario ? Alignment.centerRight : Alignment.centerLeft,
                              child: Container(
                                constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: esUsuario ? AppColors.primario : Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(14),
                                  border: esUsuario ? null : Border.all(color: Colors.grey.shade300),
                                ),
                                child: SelectableText(
                                  msg['contenido'] ?? '',
                                  style: TextStyle(
                                    color: esUsuario ? Colors.white : Colors.black87,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),

                // Zona inferior: Aviso Legal de Cierre + Botón de Abogados (si terminó) o Caja de Texto
                if (limiteAlcanzado)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8)],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.amber.shade300),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.info_outline, size: 18, color: Colors.amber),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Recuerda: Esta orientación inicial por IA es meramente informativa. Para un dictamen formal sobre tu caso, agenda 1 hora con un abogado especialista.',
                                  style: TextStyle(fontSize: 12, color: Colors.black87),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          ramaNombre != null
                              ? 'Especialidad recomendada: $ramaNombre'
                              : 'Selecciona un especialista para continuar tu caso',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton.icon(
                            icon: const Icon(Icons.workspace_premium),
                            label: const Text('Ver Abogados, Horarios y Tarifas (1 Hora)'),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ContratarAsesoriaScreen(
                                    casoId: widget.casoId,
                                    ramaIdFiltro: _caso!['rama_id'],
                                  ),
                                ),
                              ).then((_) => _cargarCasoYMensajes());
                            },
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Row(
                        children: [
                          Expanded(
                            child: CallbackShortcuts(
                              bindings: {
                                const SingleActivator(LogicalKeyboardKey.enter): _enviarPregunta,
                              },
                              child: TextField(
                                controller: _mensajeCtrl,
                                maxLines: 3,
                                minLines: 1,
                                textInputAction: TextInputAction.send,
                                onSubmitted: (_) => _enviarPregunta(),
                                decoration: const InputDecoration(
                                  hintText: 'Escribe tu consulta legal aquí...',
                                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: _enviando ? null : _enviarPregunta,
                            icon: const Icon(Icons.send),
                            tooltip: 'Enviar pregunta',
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
