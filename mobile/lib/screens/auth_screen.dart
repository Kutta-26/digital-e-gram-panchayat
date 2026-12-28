import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../api_service.dart';
import '../theme.dart';
import 'admin_home.dart';
import 'citizen_home.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isAdminPortal = false;
  bool _isSignup = false;
  bool _loading = false;
  bool _sendingOtp = false;
  bool _otpSent = false;
  bool _obscurePassword = true;
  String _otpChannel = 'email'; // 'email' or 'phone'
  String? _devOtpHint;

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _wardCtrl = TextEditingController(text: '3');
  final _otpCtrl = TextEditingController();

  final _nameRegex = RegExp(r'^[A-Za-z][A-Za-z\s.]{1,59}$');
  final _emailRegex = RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');
  final _phoneRegex = RegExp(r'^[6-9]\d{9}$');
  final _otpRegex = RegExp(r'^\d{6}$');

  /// Validates all required signup fields and returns a list of error messages.
  List<String> _validateSignupFields() {
    final errors = <String>[];
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim().toLowerCase();
    final phone = _phoneCtrl.text.trim();
    final password = _passwordCtrl.text.trim();
    final wardText = _wardCtrl.text.trim();
    final ward = int.tryParse(wardText);

    if (name.isEmpty) {
      errors.add('• Full Name is required.');
    } else if (!_nameRegex.hasMatch(name)) {
      errors.add('• Full Name must contain letters and spaces only (min 2 chars).');
    }

    if (email.isEmpty) {
      errors.add('• Email Address is required.');
    } else if (!_emailRegex.hasMatch(email)) {
      errors.add('• Email Address is invalid (e.g., name@example.com).');
    }

    if (phone.isEmpty) {
      errors.add('• Mobile Number is required.');
    } else if (!_phoneRegex.hasMatch(phone)) {
      errors.add('• Mobile Number must be 10 digits starting with 6–9.');
    }

    if (password.isEmpty) {
      errors.add('• Password is required.');
    } else if (password.length < 6) {
      errors.add('• Password must be at least 6 characters long.');
    }

    if (wardText.isEmpty) {
      errors.add('• Ward Number is required.');
    } else if (ward == null || ward <= 0) {
      errors.add('• Ward Number must be a valid positive number.');
    }

    return errors;
  }

  Future<void> _sendOtp() async {
    final errors = _validateSignupFields();
    if (errors.isNotEmpty) {
      await showAppDialog(
        context,
        title: 'Required Details Missing / Invalid',
        message: 'Please fix the following before requesting an OTP:\n\n${errors.join('\n')}',
        isError: true,
      );
      return;
    }

    final email = _emailCtrl.text.trim().toLowerCase();
    final phone = _phoneCtrl.text.trim();

    setState(() {
      _sendingOtp = true;
      _devOtpHint = null;
    });
    try {
      final res = await ApiService.sendOtp(
        channel: _otpChannel,
        email: _otpChannel == 'email' ? email : null,
        phone: _otpChannel == 'phone' ? phone : null,
      );
      setState(() {
        _otpSent = true;
        _devOtpHint = res['dev_otp']?.toString();
      });
      if (!mounted) return;
      await showAppDialog(
        context,
        title: 'OTP Sent',
        message:
            'A 6-digit OTP has been sent to your ${_otpChannel == 'email' ? 'email ($email)' : 'mobile number ($phone)'}.'
            '${_devOtpHint != null ? '\n\nLocal Dev OTP: $_devOtpHint' : ''}',
      );
    } catch (e) {
      if (!mounted) return;
      await showAppDialog(
        context,
        title: 'OTP Error',
        message: e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _sendingOtp = false);
    }
  }

  Future<void> _submit() async {
    if (_isSignup) {
      final errors = _validateSignupFields();
      final otp = _otpCtrl.text.trim();
      if (!_otpSent) {
        errors.add('• OTP Verification is required — tap "Send OTP" first.');
      } else if (!_otpRegex.hasMatch(otp)) {
        errors.add('• Please enter the 6-digit OTP sent to your $_otpChannel.');
      }

      if (errors.isNotEmpty) {
        await showAppDialog(
          context,
          title: 'Cannot Create Account',
          message: 'Please complete the following:\n\n${errors.join('\n')}',
          isError: true,
        );
        return;
      }
    } else {
      final email = _emailCtrl.text.trim().toLowerCase();
      final password = _passwordCtrl.text.trim();
      final errors = <String>[];
      if (email.isEmpty || !_emailRegex.hasMatch(email)) {
        errors.add('• Valid Email Address is required.');
      }
      if (password.isEmpty) {
        errors.add('• Password is required.');
      }
      if (errors.isNotEmpty) {
        await showAppDialog(
          context,
          title: 'Missing Details',
          message: errors.join('\n'),
          isError: true,
        );
        return;
      }
    }

    final email = _emailCtrl.text.trim().toLowerCase();
    final password = _passwordCtrl.text.trim();

    setState(() => _loading = true);
    try {
      Map<String, dynamic> res;
      if (_isSignup) {
        res = await ApiService.signup(
          name: _nameCtrl.text.trim(),
          email: email,
          phone: _phoneCtrl.text.trim(),
          password: password,
          wardNumber: int.parse(_wardCtrl.text.trim()),
          targetGroup: 'all',
          otpChannel: _otpChannel,
          otpCode: _otpCtrl.text.trim(),
        );
      } else {
        res = await ApiService.login(email: email, password: password);
      }

      final user = res['user'] as Map<String, dynamic>;
      final role = (user['role'] ?? 'citizen').toString();

      // Enforce separate portals on login
      if (!_isSignup && _isAdminPortal && role != 'admin') {
        ApiService.logout();
        if (!mounted) return;
        await showAppDialog(
          context,
          title: 'Access Denied',
          message: 'This account is a Citizen account. Please switch to the Citizen Portal.',
          isError: true,
        );
        return;
      }

      if (!mounted) return;
      if (_isSignup) {
        await showAppDialog(
          context,
          title: 'Account Created Successfully',
          message:
              'Welcome, ${user['name']}! Your account has been verified via ${_otpChannel.toUpperCase()} OTP and created successfully.',
        );
      }

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => role == 'admin' ? const AdminHome() : const CitizenHome(),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      await showAppDialog(
        context,
        title: _isSignup ? 'Signup Failed' : 'Login Failed',
        message: e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _resetOtpState() {
    setState(() {
      _otpSent = false;
      _devOtpHint = null;
      _otpCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final canVerifySignup =
        !_isSignup || (_otpSent && _otpRegex.hasMatch(_otpCtrl.text.trim()));

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CircleAvatar(
                        radius: 28,
                        backgroundColor: AppTheme.primary,
                        child: Icon(Icons.account_balance, color: Colors.white, size: 30),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Digital E-Gram Panchayat',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Local AI-Powered Rural Governance',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                      ),
                      const SizedBox(height: 20),

                      // Role Portal Switcher
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: false,
                            icon: Icon(Icons.person_outline),
                            label: Text('Citizen'),
                          ),
                          ButtonSegment(
                            value: true,
                            icon: Icon(Icons.admin_panel_settings_outlined),
                            label: Text('Admin'),
                          ),
                        ],
                        selected: {_isAdminPortal},
                        onSelectionChanged: (s) {
                          setState(() {
                            _isAdminPortal = s.first;
                            if (_isAdminPortal) _isSignup = false;
                            _resetOtpState();
                          });
                        },
                      ),
                      const SizedBox(height: 20),

                      if (_isSignup) ...[
                        TextField(
                          controller: _nameCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Full Name *',
                            hintText: 'Letters and spaces only',
                            prefixIcon: Icon(Icons.badge_outlined),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        onChanged: (_) {
                          if (_otpSent && _otpChannel == 'email') _resetOtpState();
                        },
                        decoration: InputDecoration(
                          labelText: _isAdminPortal ? 'Admin Email *' : 'Email Address *',
                          hintText: 'name@example.com',
                          prefixIcon: const Icon(Icons.email_outlined),
                        ),
                      ),
                      if (_isSignup) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          onChanged: (_) {
                            if (_otpSent && _otpChannel == 'phone') _resetOtpState();
                          },
                          decoration: const InputDecoration(
                            labelText: 'Mobile Number *',
                            hintText: '10-digit mobile number',
                            prefixIcon: Icon(Icons.phone_android_outlined),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passwordCtrl,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: 'Password *',
                          hintText: _isSignup ? 'Minimum 6 characters' : null,
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword ? Icons.visibility_off : Icons.visibility,
                            ),
                            onPressed: () =>
                                setState(() => _obscurePassword = !_obscurePassword),
                          ),
                        ),
                        onSubmitted: (_) {
                          if (!_isSignup) _submit();
                        },
                      ),
                      if (_isSignup) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _wardCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(
                            labelText: 'Ward Number *',
                            prefixIcon: Icon(Icons.location_on_outlined),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Verify Account via OTP *',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'email',
                              icon: Icon(Icons.email_outlined),
                              label: Text('Email OTP'),
                            ),
                            ButtonSegment(
                              value: 'phone',
                              icon: Icon(Icons.sms_outlined),
                              label: Text('Phone OTP'),
                            ),
                          ],
                          selected: {_otpChannel},
                          onSelectionChanged: (s) {
                            setState(() {
                              _otpChannel = s.first;
                              _otpSent = false;
                              _devOtpHint = null;
                              _otpCtrl.clear();
                            });
                          },
                        ),
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _otpCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(6),
                                ],
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: '6-digit OTP *',
                                  prefixIcon: Icon(Icons.pin_outlined),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              height: 52,
                              child: OutlinedButton(
                                onPressed: _sendingOtp ? null : _sendOtp,
                                child: _sendingOtp
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : Text(_otpSent ? 'Resend' : 'Send OTP'),
                              ),
                            ),
                          ],
                        ),
                        if (_devOtpHint != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'Dev OTP: $_devOtpHint (also printed in FastAPI terminal)',
                              style: TextStyle(fontSize: 12, color: Colors.green.shade800),
                            ),
                          ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: (_loading || !canVerifySignup) ? null : _submit,
                        child: _loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(_isSignup
                                ? 'Verify OTP & Create Account'
                                : _isAdminPortal
                                    ? 'Login to Admin Dashboard'
                                    : 'Login to Citizen Portal'),
                      ),
                      const SizedBox(height: 12),
                      if (!_isAdminPortal)
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _isSignup = !_isSignup;
                              _resetOtpState();
                            });
                          },
                          child: Text(
                            _isSignup
                                ? 'Already have an account? Login'
                                : 'New citizen? Create an account',
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Demo Admin: admin@egram.in / admin123',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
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
    );
  }
}
