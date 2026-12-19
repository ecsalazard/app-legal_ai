import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'screens/auth/splash_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/client/client_dashboard.dart';
import 'screens/admin/admin_dashboard.dart';
import 'screens/lawyer/lawyer_dashboard.dart';
import 'screens/auth/registro_abogado_web_screen.dart';
import '../../config/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    // 1. Cargar variables de entorno desde el archivo .env
    await dotenv.load(fileName: '.env').catchError((_) {});
    const urlDefine = String.fromEnvironment('SUPABASE_URL');
    const keyDefine = String.fromEnvironment('SUPABASE_ANON_KEY');

    final supabaseUrl = urlDefine.isNotEmpty ? urlDefine : (dotenv.env['SUPABASE_URL'] ?? '');
    final supabaseAnonKey = keyDefine.isNotEmpty ? keyDefine : (dotenv.env['SUPABASE_ANON_KEY'] ?? '');
    // 2. Inicializar cliente de Supabase
    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseAnonKey,
    );
    runApp(const AppLegalAI());
  } catch (e) {
    runApp(
      MaterialApp(
        theme: AppColors.obtenerTema(),
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: SelectableText('Error al iniciar aplicación:\n$e'),
            ),
          ),
        ),
      ),
    );
  }
}

// Acceso global rápido al cliente de Supabase en toda la app
final supabase = Supabase.instance.client;

class AppLegalAI extends StatelessWidget {
  const AppLegalAI({super.key});

  @override
  Widget build(BuildContext context) {
  return MaterialApp(
      title: 'Iurix · Asistencia Legal Inteligente',
      debugShowCheckedModeBanner: false,
      routes: {
        '/registro-abogado': (_) => const RegistroAbogadoWebScreen(),
      },
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primario, // Azul marino institucional / jurídico
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          filled: true,
          fillColor: Colors.grey.shade50,
        ),
      ),
      home: (Uri.base.fragment.contains('registro-abogado') ||
              Uri.base.queryParameters['registro'] == 'abogado')
          ? const RegistroAbogadoWebScreen()
          : const SplashScreen(siguientePantalla: AuthGate()), // (o el widget que tenías en home:)
    );
  }
}

/// Enrutador principal: Verifica sesión activa y redirige según el rol en la tabla 'perfiles'
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  Future<String> _obtenerRolUsuario(String userId) async {
    try {
      final response = await supabase
          .from('perfiles')
          .select('rol')
          .eq('id', userId)
          .single();
      return response['rol'] as String? ?? 'cliente';
    } catch (e) {
      return 'cliente';
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final session = snapshot.data?.session;

        // Si no hay sesión, mostrar Login / Registro
        if (session == null) {
          return const LoginScreen();
        }

        // Si hay sesión, consultar su rol y redirigir
        return FutureBuilder<String>(
          future: _obtenerRolUsuario(session.user.id),
          builder: (context, rolSnapshot) {
            if (rolSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Cargando perfil...'),
                    ],
                  ),
                ),
              );
            }

            final rol = rolSnapshot.data ?? 'cliente';

            if (rol == 'admin' || rol == 'superadmin') {
              return const AdminDashboard();
            } else if (rol == 'abogado') {
              return const LawyerDashboard();
            } else {
              return const ClientDashboard();
            }
          },
        );
      },
    );
  }
}
