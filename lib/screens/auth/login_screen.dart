import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import 'registro_abogado_web_screen.dart';
import '../../config/app_theme.dart';
import '../../main.dart';
import '../../utils/form_helpers.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _esRegistro = true;
  bool _cargando = false;

  final _nombreController = TextEditingController();
  final _telefonoController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _nombreController.dispose();
    _telefonoController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _autenticar() async {
    if (_cargando) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _cargando = true);

    try {
      if (_esRegistro) {
        final authRes = await supabase.auth.signUp(
          email: _emailController.text.trim().toLowerCase(),
          password: _passwordController.text.trim(),
          data: {
            'nombre_completo': _nombreController.text.trim(),
            'telefono': _telefonoController.text.trim().replaceAll(RegExp(r'[\s\-()]'), ''),
          },
        );
        if (authRes.user != null) {
          await supabase.from('perfiles').update({
            'acepto_terminos_cliente': true,
            'fecha_acepto_terminos_cliente': DateTime.now().toIso8601String(),
          }).eq('id', authRes.user!.id);
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('¡Cuenta creada con éxito! Ya tienes consultas legales gratis.'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        await supabase.auth.signInWithPassword(
          email: _emailController.text.trim().toLowerCase(),
          password: _passwordController.text.trim(),
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.red.shade700),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ocurrió un error inesperado. Intenta de nuevo.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _recuperarPassword() async {
    final errorEmail = FormValidators.validarEmail(_emailController.text);
    if (errorEmail != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorEmail)),
      );
      return;
    }

    try {
      await supabase.auth.resetPasswordForEmail(_emailController.text.trim().toLowerCase());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Te enviamos un enlace a tu correo para restablecer tu contraseña.'),
            backgroundColor: Colors.blue,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo enviar el correo de recuperación.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter): _autenticar,
        },
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                elevation: 3,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(28.0),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          'assets/images/logo.png',
                          width: 320,
                          height: null,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.medium,
                        ),
                        //const Icon(Icons.balance, size: 56, color: Color(0xFF1B365D)),
                        const SizedBox(height: 12),
                        Text(
                          _esRegistro ? 'Crea tu Cuenta Legal' : 'Bienvenido de nuevo',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _esRegistro
                              ? 'Regístrate y obtén consultas legales gratuitas con IA'
                              :'',
                              //: 'Asesoría jurídica especializada en Venezuela',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                        const SizedBox(height: 22),

                        if (_esRegistro) ...[
                          TextFormField(
                            controller: _nombreController,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Nombre y Apellido',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                            validator: (v) => v == null || v.trim().length < 3 ? 'Ingresa tu nombre completo' : null,
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _telefonoController,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.next,
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s\-()]'))],
                            decoration: const InputDecoration(
                              labelText: 'Teléfono Móvil (ej. +584121234567)',
                              prefixIcon: Icon(Icons.phone_android_outlined),
                            ),
                            validator: FormValidators.validarTelefono,
                          ),
                          const SizedBox(height: 14),
                        ],

                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Correo Electrónico',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                          validator: FormValidators.validarEmail,
                        ),
                        const SizedBox(height: 14),
                      CampoPasswordOjito(
                        controller: _passwordController,
                        labelText: 'Contraseña',
                        maxLength: _esRegistro ? 64 : null,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _autenticar(),
                        helperText: _esRegistro ? FormValidators.leyendaPassword : null,
                        helperMaxLines: 3,
                        validator: FormValidators.validarPassword,
                      ),

                        if (!_esRegistro)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _recuperarPassword,
                              child: const Text('¿Olvidaste tu contraseña?'),
                            ),
                          )
                        else
                          const SizedBox(height: 20),

                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton(
                            onPressed: _cargando ? null : _autenticar,
                            child: _cargando
                                ? const SizedBox(
                                    height: 22,
                                    width: 22,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : Text(_esRegistro ? 'Registrarme Gratis' : 'Iniciar Sesión'),
                          ),
                        ),
                        const SizedBox(height: 16),

                      TextButton(
                        onPressed: () => setState(() => _esRegistro = !_esRegistro),
                        child: Text.rich(
                          TextSpan(
                            text: _esRegistro ? '¿Ya tienes cuenta? Inicia sesión ' : '¿No tienes cuenta? Regístrate ',
                            children: const [
                              TextSpan(
                                text: 'aquí',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          if (kIsWeb) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const RegistroAbogadoWebScreen()),
                            );
                          } else {
                            final res = await supabase
                                .from('configuracion_app')
                                .select('valor')
                                .eq('clave', 'url_portal_web')
                                .maybeSingle();
                            final urlStr = (res?['valor'] ?? '').toString().trim();
                            if (urlStr.isNotEmpty) {
                              await launchUrl(Uri.parse(urlStr), mode: LaunchMode.externalApplication);
                            }
                          }
                        },
                        child: Text.rich(
                          TextSpan(
                            //text: '¿Eres Abogado? Trabaja con nosotros ',
                            text: '¿Eres Abogado? Únete a nuestro equipo ',
                            style: TextStyle(color: AppColors.secundario),
                            children: const [
                              TextSpan(
                                text: 'aquí',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
