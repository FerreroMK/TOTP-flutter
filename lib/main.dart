import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:otp/otp.dart';
import 'dart:async';
import 'dart:convert';

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TOTP Authenticator',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: HomePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class TOTPAccount {
  final String id;
  final String serviceName;
  final String secret;
  final String? issuer;

  TOTPAccount({
    required this.id,
    required this.serviceName,
    required this.secret,
    this.issuer,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'serviceName': serviceName,
      'secret': secret,
      'issuer': issuer,
    };
  }

  factory TOTPAccount.fromJson(Map<String, dynamic> json) {
    return TOTPAccount(
      id: json['id'],
      serviceName: json['serviceName'],
      secret: json['secret'],
      issuer: json['issuer'],
    );
  }
}

class HomePage extends StatefulWidget {
  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final FlutterSecureStorage storage = FlutterSecureStorage();
  List<TOTPAccount> accounts = [];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _loadAccounts();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer = Timer.periodic(Duration(seconds: 1), (timer) {
      setState(() {});
    });
  }

  Future<void> _loadAccounts() async {
    try {
      final accountsJson = await storage.read(key: 'totp_accounts');
      if (accountsJson != null) {
        final List<dynamic> accountsList = jsonDecode(accountsJson);
        setState(() {
          accounts = accountsList.map((json) => TOTPAccount.fromJson(json)).toList();
        });
      }
    } catch (e) {
      print('Error loading accounts: $e');
    }
  }

  Future<void> _saveAccounts() async {
    try {
      final accountsJson = jsonEncode(accounts.map((account) => account.toJson()).toList());
      await storage.write(key: 'totp_accounts', value: accountsJson);
    } catch (e) {
      print('Error saving accounts: $e');
    }
  }

  Future<void> _addAccount(TOTPAccount account) async {
    setState(() {
      accounts.add(account);
    });
    await _saveAccounts();
  }

  Future<void> _removeAccount(String accountId) async {
    setState(() {
      accounts.removeWhere((account) => account.id == accountId);
    });
    await _saveAccounts();
  }

  String _generateTOTP(String secret) {
    try {
      return OTP.generateTOTPCodeString(
        secret,
        DateTime.now().millisecondsSinceEpoch,
        length: 6,
        interval: 30,
        algorithm: Algorithm.SHA1,
        isGoogle: true,
      );
    } catch (e) {
      return '------';
    }
  }

  double _getProgress() {
    final now = DateTime.now();
    final seconds = now.second % 30;
    return seconds / 30.0;
  }

  int _getSecondsRemaining() {
    final now = DateTime.now();
    return 30 - (now.second % 30);
  }

  void _showAddAccountDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => AddAccountBottomSheet(
        onAccountAdded: _addAccount,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'TOTP Authenticator',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: accounts.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.security,
                    size: 64,
                    color: Colors.grey,
                  ),
                  SizedBox(height: 16),
                  Text(
                    'No hay cuentas agregadas',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.grey[600],
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Toca el botón + para agregar una cuenta',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[500],
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: EdgeInsets.all(16),
              itemCount: accounts.length,
              itemBuilder: (context, index) {
                final account = accounts[index];
                final totpCode = _generateTOTP(account.secret);
                final progress = _getProgress();
                final secondsRemaining = _getSecondsRemaining();

                return Dismissible(
                  key: Key(account.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    color: Colors.red,
                    child: Icon(
                      Icons.delete,
                      color: Colors.white,
                    ),
                  ),
                  confirmDismiss: (direction) async {
                    return await showDialog(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text('Eliminar cuenta'),
                        content: Text('¿Estás seguro de eliminar ${account.serviceName}?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(false),
                            child: Text('Cancelar'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(true),
                            child: Text('Eliminar'),
                            style: TextButton.styleFrom(foregroundColor: Colors.red),
                          ),
                        ],
                      ),
                    );
                  },
                  onDismissed: (direction) {
                    _removeAccount(account.id);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('${account.serviceName} eliminada')),
                    );
                  },
                  child: Card(
                    elevation: 2,
                    margin: EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  account.serviceName,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (account.issuer != null && account.issuer != account.serviceName)
                                  Text(
                                    account.issuer!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                SizedBox(height: 8),
                                GestureDetector(
                                  onTap: () {
                                    Clipboard.setData(ClipboardData(text: totpCode));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Código copiado al portapapeles'),
                                        duration: Duration(seconds: 1),
                                      ),
                                    );
                                  },
                                  child: Container(
                                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: Colors.grey[100],
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      totpCode,
                                      style: TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 4,
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: 16),
                          Column(
                            children: [
                              SizedBox(
                                width: 60,
                                height: 60,
                                child: Stack(
                                  children: [
                                    CircularProgressIndicator(
                                      value: 1.0 - progress,
                                      strokeWidth: 4,
                                      backgroundColor: Colors.grey[300],
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        secondsRemaining <= 5 ? Colors.red : Colors.blue,
                                      ),
                                    ),
                                    Center(
                                      child: Text(
                                        '$secondsRemaining',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: secondsRemaining <= 5 ? Colors.red : Colors.blue,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddAccountDialog,
        child: Icon(Icons.add),
        tooltip: 'Agregar cuenta',
      ),
    );
  }
}

class AddAccountBottomSheet extends StatefulWidget {
  final Function(TOTPAccount) onAccountAdded;

  AddAccountBottomSheet({required this.onAccountAdded});

  @override
  _AddAccountBottomSheetState createState() => _AddAccountBottomSheetState();
}

class _AddAccountBottomSheetState extends State<AddAccountBottomSheet> {
  final TextEditingController _serviceController = TextEditingController();
  final TextEditingController _secretController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Agregar cuenta TOTP',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _scanQRCode,
            icon: Icon(Icons.qr_code_scanner),
            label: Text('Escanear código QR'),
            style: ElevatedButton.styleFrom(
              padding: EdgeInsets.symmetric(vertical: 12),
            ),
          ),
          SizedBox(height: 16),
          Divider(),
          SizedBox(height: 16),
          Text(
            'O ingresar manualmente:',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: 12),
          TextField(
            controller: _serviceController,
            decoration: InputDecoration(
              labelText: 'Nombre del servicio',
              hintText: 'Ej: Google, GitHub, etc.',
              border: OutlineInputBorder(),
            ),
          ),
          SizedBox(height: 12),
          TextField(
            controller: _secretController,
            decoration: InputDecoration(
              labelText: 'Clave secreta (Base32)',
              hintText: 'JBSWY3DPEHPK3PXP',
              border: OutlineInputBorder(),
            ),
          ),
          SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Cancelar'),
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _addManualAccount,
                  child: Text('Agregar'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _scanQRCode() async {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => QRScannerPage(
          onQRScanned: (account) {
            Navigator.pop(context);
            Navigator.pop(context);
            widget.onAccountAdded(account);
          },
        ),
      ),
    );
  }

  void _addManualAccount() {
    if (_serviceController.text.trim().isEmpty || _secretController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Por favor completa todos los campos')),
      );
      return;
    }

    final account = TOTPAccount(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      serviceName: _serviceController.text.trim(),
      secret: _secretController.text.trim().replaceAll(' ', ''),
    );

    Navigator.pop(context);
    widget.onAccountAdded(account);
  }
}

class QRScannerPage extends StatefulWidget {
  final Function(TOTPAccount) onQRScanned;

  QRScannerPage({required this.onQRScanned});

  @override
  _QRScannerPageState createState() => _QRScannerPageState();
}

class _QRScannerPageState extends State<QRScannerPage> {
  MobileScannerController cameraController = MobileScannerController();
  bool isScanning = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Escanear código QR'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            color: Colors.white,
            icon: ValueListenableBuilder(
              valueListenable: cameraController.torchState,
              builder: (context, state, child) {
                switch (state) {
                  case TorchState.off:
                    return const Icon(Icons.flash_off, color: Colors.grey);
                  case TorchState.on:
                    return const Icon(Icons.flash_on, color: Colors.yellow);
                  default:
                    return const Icon(Icons.flash_off, color: Colors.grey);
                }
              },
            ),
            iconSize: 32.0,
            onPressed: () => cameraController.toggleTorch(),
          ),
          IconButton(
            color: Colors.white,
            icon: ValueListenableBuilder(
              valueListenable: cameraController.cameraFacingState,
              builder: (context, state, child) {
                switch (state) {
                  case CameraFacing.front:
                    return const Icon(Icons.camera_front);
                  case CameraFacing.back:
                    return const Icon(Icons.camera_rear);
                  default:
                    return const Icon(Icons.camera_rear);
                }
              },
            ),
            iconSize: 32.0,
            onPressed: () => cameraController.switchCamera(),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            flex: 5,
            child: MobileScanner(
              controller: cameraController,
              onDetect: _onDetect,
            ),
          ),
          Expanded(
            flex: 1,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Apunta la cámara al código QR',
                    style: TextStyle(fontSize: 16),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'El código se detectará automáticamente',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _onDetect(BarcodeCapture capture) {
    if (!isScanning) return;
    
    final List<Barcode> barcodes = capture.barcodes;
    for (final barcode in barcodes) {
      if (barcode.rawValue != null) {
        setState(() {
          isScanning = false;
        });
        cameraController.stop();
        _processQRData(barcode.rawValue!);
        break;
      }
    }
  }

  void _processQRData(String qrData) {
    try {
      // Formato esperado: otpauth://totp/NOMBRE?secret=XXXX&issuer=SERVICIO
      final uri = Uri.parse(qrData);
      
      if (uri.scheme != 'otpauth' || uri.host != 'totp') {
        _showError('Código QR no válido para TOTP');
        return;
      }

      final secret = uri.queryParameters['secret'];
      if (secret == null || secret.isEmpty) {
        _showError('No se encontró la clave secreta en el QR');
        return;
      }

      String serviceName = uri.queryParameters['issuer'] ?? '';
      if (serviceName.isEmpty && uri.pathSegments.isNotEmpty) {
        serviceName = Uri.decodeComponent(uri.pathSegments.last);
        // Remover el issuer del nombre si está presente
        if (serviceName.contains(':')) {
          serviceName = serviceName.split(':').last;
        }
      }
      if (serviceName.isEmpty) {
        serviceName = 'Servicio desconocido';
      }

      final account = TOTPAccount(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        serviceName: serviceName,
        secret: secret,
        issuer: uri.queryParameters['issuer'],
      );

      widget.onQRScanned(account);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cuenta $serviceName agregada exitosamente')),
      );
      
    } catch (e) {
      _showError('Error al procesar el código QR: ${e.toString()}');
    }
  }

  void _showError(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Error'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    cameraController.dispose();
    super.dispose();
  }
}