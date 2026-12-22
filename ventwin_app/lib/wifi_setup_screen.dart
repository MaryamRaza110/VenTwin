
import 'package:flutter/material.dart';
import 'wifi_credentials.dart';
import 'system_setup.dart';

class WifiSetupScreen extends StatefulWidget {
  final String username;
  final String email;

  const WifiSetupScreen({
    super.key,
    required this.username,
    required this.email,
  });

  @override
  State<WifiSetupScreen> createState() => _WifiSetupScreenState();
}

class _WifiSetupScreenState extends State<WifiSetupScreen> {
  final TextEditingController ssidController =
      TextEditingController();

  final TextEditingController passwordController =
      TextEditingController();

  final _formKey = GlobalKey<FormState>();

  bool isLoading = false;
  bool hidePassword = true;

  Future<void> connectESP32() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      final success = await WifiCredentials.sendCredentials(
        ssid: ssidController.text.trim(),
        password: passwordController.text,
      );

      if (!mounted) return;

      if (success) {
        // Open System Setup immediately after successful connection.
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => SystemSetupScreen(
              username: widget.username,
              email: widget.email,
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Connection failed. Check your Wi-Fi name, password, '
              'and 2.4 GHz network.',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Connection error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    ssidController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF142B4A);
    const blue = Color(0xFF2475C8);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        title: const Text(
          'Wi-Fi Configuration',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: navy,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 15),

              const Center(
                child: Icon(
                  Icons.wifi,
                  size: 75,
                  color: blue,
                ),
              ),

              const SizedBox(height: 20),

              const Center(
                child: Text(
                  'Connect Your VenTwin Device',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: navy,
                  ),
                ),
              ),

              const SizedBox(height: 12),

              const Text(
                'Enter the Wi-Fi network details that your '
                'ESP32 should use to connect to the internet.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.black54,
                ),
              ),

              const SizedBox(height: 25),

              const Text(
                'Wi-Fi Name (SSID)',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: navy,
                ),
              ),

              const SizedBox(height: 8),

              TextFormField(
                controller: ssidController,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter your Wi-Fi name';
                  }
                  return null;
                },
                decoration: InputDecoration(
                  hintText: 'Enter Wi-Fi name',
                  prefixIcon: const Icon(Icons.wifi),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              const Text(
                'Wi-Fi Password',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: navy,
                ),
              ),

              const SizedBox(height: 8),

              TextFormField(
                controller: passwordController,
                obscureText: hidePassword,
                decoration: InputDecoration(
                  hintText: 'Enter Wi-Fi password',
                  prefixIcon: const Icon(Icons.lock),
                  suffixIcon: IconButton(
                    icon: Icon(
                      hidePassword
                          ? Icons.visibility_off
                          : Icons.visibility,
                    ),
                    onPressed: () {
                      setState(() {
                        hidePassword = !hidePassword;
                      });
                    },
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),

              const SizedBox(height: 25),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F1FC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Before connecting',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: navy,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      '1. Connect your phone to VenTwin-Setup Wi-Fi.\n'
                      '2. Enter the Wi-Fi name and password that '
                      'your ESP32 should connect to.\n'
                      '3. Press Connect ESP32.',
                      style: TextStyle(
                        height: 1.6,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: isLoading ? null : connectESP32,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: blue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: isLoading
                      ? const CircularProgressIndicator(
                          color: Colors.white,
                        )
                      : const Text(
                          'Connect ESP32',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
