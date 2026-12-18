import 'package:flutter/material.dart';
import 'package:frontend/models/auth_models.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/services/file_helper.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.apiService,
    required this.onAuthenticated,
  });

  final ResumeApiService apiService;
  final ValueChanged<AuthSession> onAuthenticated;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();

  bool _isRegisterMode = false;
  bool _isLoading = false;
  bool _isGoogleWaiting = false;
  bool _googlePollingCancelled = false;
  bool _showResendButton = false;
  String? _error;
  String? _infoMessage;

  @override
  void dispose() {
    _googlePollingCancelled = true;
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.length < 6) {
      setState(() {
        _error = 'Enter a valid email and a password of at least 6 characters.';
        _infoMessage = null;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      _infoMessage = null;
      _showResendButton = false;
    });

    try {
      final AuthSession session;
      if (_isRegisterMode) {
        session = await widget.apiService.register(
          email: email,
          password: password,
          fullName: _nameController.text,
        );
      } else {
        session = await widget.apiService.login(
          email: email,
          password: password,
        );
      }
      if (!mounted) return;
      if (session.verificationRequired) {
        setState(() {
          _isRegisterMode = false;
          _error = null;
          _showResendButton = true;
          _infoMessage = session.message ??
              'Verification email sent to $email. Please check your inbox and verify before signing in.';
        });
        return;
      }
      widget.onAuthenticated(session);
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _showResendButton = e.statusCode == 403 ||
            e.message.toLowerCase().contains('verify your email');
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _resendVerification() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.length < 6) {
      setState(() {
        _error = 'Enter your email and password first to resend verification.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final msg = await widget.apiService.resendVerificationEmail(
        email: email,
        password: password,
      );
      if (!mounted) return;
      setState(() {
        _infoMessage = msg;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _startGoogleSignIn() async {
    setState(() {
      _isGoogleWaiting = true;
      _googlePollingCancelled = false;
      _error = null;
    });

    try {
      final start = await widget.apiService.startFirebaseGoogleLogin();
      await openUrlInBrowser(start.authUrl);

      for (int attempt = 0; attempt < 80; attempt++) {
        if (!mounted || _googlePollingCancelled) return;
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        if (!mounted || _googlePollingCancelled) return;

        final session = await widget.apiService.pollFirebaseGoogleLogin(
          start.sessionId,
        );
        if (session != null) {
          if (!mounted) return;
          widget.onAuthenticated(session);
          Navigator.of(context).pop();
          return;
        }
      }

      if (!mounted || _googlePollingCancelled) return;
      setState(() {
        _error = 'Google Sign-In timed out. Please try again.';
      });
    } catch (e) {
      if (!mounted || _googlePollingCancelled) return;
      setState(() {
        _error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isGoogleWaiting = false;
        });
      }
    }
  }

  void _cancelGoogleSignIn() {
    setState(() {
      _googlePollingCancelled = true;
      _isGoogleWaiting = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isRegisterMode ? 'Create Account' : 'Sign In'),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Login')),
                        ButtonSegment(value: true, label: Text('Register')),
                      ],
                      selected: {_isRegisterMode},
                      onSelectionChanged: (_isLoading || _isGoogleWaiting)
                          ? null
                          : (values) {
                              setState(() {
                                _isRegisterMode = values.first;
                                _error = null;
                                _infoMessage = null;
                                _showResendButton = false;
                              });
                            },
                    ),
                    const SizedBox(height: 20),
                    if (_isRegisterMode) ...[
                      TextField(
                        controller: _nameController,
                        decoration: const InputDecoration(
                          labelText: 'Full Name (Optional)',
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.email_outlined),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passwordController,
                      obscureText: true,
                      onSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        prefixIcon: Icon(Icons.lock_outline),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (_infoMessage != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.green.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.mark_email_read_outlined,
                              size: 20,
                              color: Colors.green,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _infoMessage!,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _error!,
                          style: TextStyle(color: theme.colorScheme.onErrorContainer),
                        ),
                      ),
                    ],
                    if (_showResendButton) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: _isLoading ? null : _resendVerification,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Resend Verification Email'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: (_isLoading || _isGoogleWaiting) ? null : _submit,
                      child: _isLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(_isRegisterMode ? 'Create Account' : 'Sign In'),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Expanded(child: Divider()),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text('OR', style: theme.textTheme.labelSmall),
                        ),
                        const Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (_isGoogleWaiting)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton.icon(
                            onPressed: null,
                            icon: const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            label: const Text('Waiting for Google Sign-In in browser...'),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _cancelGoogleSignIn,
                            child: const Text('Cancel'),
                          ),
                        ],
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: _isLoading ? null : _startGoogleSignIn,
                        icon: const Icon(Icons.g_mobiledata, size: 26),
                        label: const Text('Continue with Google'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
