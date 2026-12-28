import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/auth_session_store.dart';
import 'data/catalog_api_client.dart';
import 'data/cloud_sync_models.dart';
import 'data/deck_package.dart';
import 'data/supabase_auth_client.dart';
import 'formatters.dart';
import 'models.dart';
import 'moderation_queue_page.dart';
import 'my_submissions_page.dart';
import 'publish_deck_page.dart';
import 'sidebar.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({
    super.key,
    required this.authClient,
    required this.catalogApiClient,
    required this.initialSession,
    required this.onSessionChanged,
    required this.decks,
    required this.onExportDeckPackage,
    required this.onCatalogChanged,
    this.initialPublishDeckName,
    this.syncStateListenable,
    this.decksListenable,
    this.onSyncNow,
  });

  final SupabaseAuthClient authClient;
  final CatalogApiClient catalogApiClient;
  final AuthSession? initialSession;
  final ValueChanged<AuthSession?> onSessionChanged;
  final List<Deck> decks;
  final Future<DeckPackage> Function(String deckName) onExportDeckPackage;
  final Future<void> Function() onCatalogChanged;
  final String? initialPublishDeckName;
  final ValueListenable<CloudSyncUiState>? syncStateListenable;
  final ValueListenable<List<Deck>>? decksListenable;
  final Future<void> Function()? onSyncNow;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final TextEditingController _displayNameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();

  AuthSession? _session;
  String? _pendingOtpEmail;
  bool _isSignUpMode = false;
  bool _isBusy = false;
  bool _isResending = false;
  String? _errorMessage;
  String? _infoMessage;
  int _pendingModerationCount = 0;

  @override
  void initState() {
    super.initState();
    _session = widget.initialSession;
    if (_session != null && _session!.isAdmin) {
      _loadPendingModerationCount();
    }
    if (_session != null && widget.initialPublishDeckName != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _openPublishDeck(initialDeckName: widget.initialPublishDeckName);
        }
      });
    }
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _updateSession(AuthSession? next) {
    setState(() {
      _session = next;
    });
    widget.onSessionChanged(next);
  }

  Future<void> _loadPendingModerationCount() async {
    final current = _session;
    if (current == null || !current.isAdmin) {
      return;
    }
    try {
      final valid = await widget.authClient.ensureValidSession(current);
      if (!mounted) {
        return;
      }
      if (valid.accessToken != current.accessToken ||
          valid.isAdmin != current.isAdmin) {
        _updateSession(valid);
      }
      final pending = await widget.catalogApiClient.fetchModerationQueue(
        accessToken: valid.accessToken,
        status: SubmissionStatus.pending,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _pendingModerationCount = pending.length;
      });
    } catch (_) {
      // Non-blocking badge refresh; fail silently when offline.
    }
  }

  Future<void> _handleAuthSubmit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final displayName = _displayNameController.text.trim();

    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _errorMessage = 'Enter a valid email address.';
        _infoMessage = null;
      });
      return;
    }
    if (password.length < 6) {
      setState(() {
        _errorMessage = 'Password must be at least 6 characters.';
        _infoMessage = null;
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      if (_isSignUpMode) {
        final outcome = await widget.authClient.signUp(
          email: email,
          password: password,
          displayName: displayName,
        );
        if (!mounted) {
          return;
        }
        if (outcome.session != null) {
          _updateSession(outcome.session);
          _passwordController.clear();
          if (outcome.session!.isAdmin) {
            await _loadPendingModerationCount();
          }
          if (mounted && widget.initialPublishDeckName != null) {
            await _openPublishDeck(
              initialDeckName: widget.initialPublishDeckName,
            );
          }
        } else {
          setState(() {
            _pendingOtpEmail = outcome.email;
            _passwordController.clear();
            _otpController.clear();
            _errorMessage = null;
            _infoMessage =
                'We sent a verification code to ${outcome.email}. '
                'Enter it below to activate your account.';
          });
        }
      } else {
        final session = await widget.authClient.signIn(
          email: email,
          password: password,
        );
        if (!mounted) {
          return;
        }
        _updateSession(session);
        _passwordController.clear();
        if (session.isAdmin) {
          await _loadPendingModerationCount();
        }
        if (mounted && widget.initialPublishDeckName != null) {
          await _openPublishDeck(
            initialDeckName: widget.initialPublishDeckName,
          );
        }
      }
    } on AuthOfflineException {
      if (!mounted) {
        return;
      }
      setState(() {
        _errorMessage =
            'No internet connection. Connect to sign in or create an account.';
      });
    } on AuthApiException catch (error) {
      if (!mounted) {
        return;
      }
      if (!_isSignUpMode && error.isEmailNotConfirmed) {
        setState(() {
          _pendingOtpEmail = email;
          _otpController.clear();
          _errorMessage = null;
          _infoMessage =
              'Your email is not confirmed yet. Enter the verification code '
              'from your email or tap Resend code.';
        });
      } else {
        setState(() {
          _errorMessage = error.message;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
        });
      }
    }
  }

  Future<void> _handleVerifyOtp() async {
    final email = _pendingOtpEmail;
    if (email == null) {
      return;
    }
    final code = _otpController.text.replaceAll(RegExp(r'\s+'), '');
    if (code.length < 6) {
      setState(() {
        _errorMessage = 'Enter the verification code from your email.';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final session = await widget.authClient.verifySignupOtp(
        email: email,
        token: code,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _pendingOtpEmail = null;
        _otpController.clear();
        _errorMessage = null;
        _infoMessage = null;
      });
      _updateSession(session);
      if (session.isAdmin) {
        await _loadPendingModerationCount();
      }
      if (mounted && widget.initialPublishDeckName != null) {
        await _openPublishDeck(initialDeckName: widget.initialPublishDeckName);
      }
    } on AuthOfflineException {
      if (!mounted) {
        return;
      }
      setState(() {
        _errorMessage =
            'No internet connection. Connect to verify your account.';
      });
    } on AuthApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _errorMessage = error.message;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
        });
      }
    }
  }

  Future<void> _handleResendOtp() async {
    final email = _pendingOtpEmail;
    if (email == null || _isBusy || _isResending) {
      return;
    }
    setState(() {
      _isResending = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    try {
      await widget.authClient.resendSignupOtp(email: email);
      if (!mounted) {
        return;
      }
      setState(() {
        _infoMessage = 'A new verification code was sent to $email.';
      });
    } on AuthOfflineException {
      if (!mounted) {
        return;
      }
      setState(() {
        _errorMessage =
            'No internet connection. Connect to resend the code.';
      });
    } on AuthApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _errorMessage = error.message;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isResending = false;
        });
      }
    }
  }

  void _exitOtpVerification() {
    setState(() {
      _pendingOtpEmail = null;
      _otpController.clear();
      _errorMessage = null;
      _infoMessage = null;
    });
  }

  Future<void> _handleSignOut() async {
    final current = _session;
    setState(() {
      _isBusy = true;
    });
    await widget.authClient.signOut(current);
    if (!mounted) {
      return;
    }
    setState(() {
      _isBusy = false;
      _pendingModerationCount = 0;
      _errorMessage = null;
      _infoMessage = null;
    });
    _updateSession(null);
  }

  Future<void> _openPublishDeck({String? initialDeckName}) async {
    final current = _session;
    if (current == null) {
      return;
    }
    final submitted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => PublishDeckPage(
          authClient: widget.authClient,
          catalogApiClient: widget.catalogApiClient,
          session: current,
          onSessionUpdated: _updateSession,
          decks: widget.decksListenable?.value ?? widget.decks,
          onExportDeckPackage: widget.onExportDeckPackage,
          initialDeckName: initialDeckName,
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    if (submitted == true) {
      if (_session?.isAdmin == true) {
        _loadPendingModerationCount();
      }
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Deck submitted for admin review.')),
      );
    }
  }

  Future<void> _openMySubmissions() async {
    final current = _session;
    if (current == null) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => MySubmissionsPage(
          authClient: widget.authClient,
          catalogApiClient: widget.catalogApiClient,
          session: current,
          onSessionUpdated: _updateSession,
        ),
      ),
    );
    if (mounted && _session?.isAdmin == true) {
      _loadPendingModerationCount();
    }
  }

  Future<void> _openModerationQueue() async {
    final current = _session;
    if (current == null || !current.isAdmin) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => ModerationQueuePage(
          authClient: widget.authClient,
          catalogApiClient: widget.catalogApiClient,
          session: current,
          onSessionUpdated: _updateSession,
          onCatalogChanged: widget.onCatalogChanged,
        ),
      ),
    );
    if (mounted && _session?.isAdmin == true) {
      _loadPendingModerationCount();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return Scaffold(
      backgroundColor: const Color(0xFFF7F5EF),
      appBar: AppBar(
        title: const Text(
          'Account',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w500,
            height: 22 / 18,
          ),
        ),
        backgroundColor: const Color(0xFF1E50A2),
        foregroundColor: Colors.white,
      ),
      body: session != null
          ? _buildSignedInBody(session)
          : (_pendingOtpEmail != null
                ? _buildOtpVerificationBody(_pendingOtpEmail!)
                : _buildSignedOutBody()),
    );
  }

  Widget _buildOtpVerificationBody(String email) {
    return SingleChildScrollView(
      key: const Key('auth_otp_view'),
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(alignment: Alignment.centerLeft, child: RecallDeckLogo()),
          const SizedBox(height: 12),
          const Text(
            'Verify your email',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w500,
              height: 26 / 20,
              color: Color(0xFF1B1C22),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Enter the verification code sent to $email '
            'to activate your account.',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              height: 18 / 13,
              color: Color(0xFF565862),
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            key: const Key('auth_otp_field'),
            controller: _otpController,
            enabled: !_isBusy && !_isResending,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
            ],
            textAlign: TextAlign.center,
            onSubmitted: (_) =>
                (_isBusy || _isResending) ? null : _handleVerifyOtp(),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              letterSpacing: 6,
              color: Color(0xFF1B1C22),
            ),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              hintText: 'Enter code',
              hintStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w400,
                letterSpacing: 0,
                color: Color(0xFF6C6E78),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFDCD8CC)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(
                  color: Color(0xFF1E50A2),
                  width: 2,
                ),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFDCD8CC)),
              ),
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFDF2F0),
                borderRadius: BorderRadius.circular(6),
                border: const Border(
                  left: BorderSide(color: Color(0xFFBE3119), width: 3),
                ),
              ),
              child: Text(
                _errorMessage!,
                style: const TextStyle(
                  fontSize: 12,
                  height: 17 / 12,
                  color: Color(0xFF8C2312),
                ),
              ),
            ),
          ],
          if (_infoMessage != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFCFE6D9),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                _infoMessage!,
                style: const TextStyle(
                  fontSize: 12,
                  height: 17 / 12,
                  color: Color(0xFF005A30),
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('auth_otp_verify_button'),
            onPressed: (_isBusy || _isResending) ? null : _handleVerifyOtp,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1E50A2),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: _isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Verify & activate',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                  ),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            key: const Key('auth_otp_resend_button'),
            onPressed: (_isBusy || _isResending) ? null : _handleResendOtp,
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF1E50A2),
              side: const BorderSide(color: Color(0xFFDCD8CC)),
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              _isResending ? 'Sending...' : 'Resend code',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const Key('auth_otp_back_button'),
            onPressed: (_isBusy || _isResending) ? null : _exitOtpVerification,
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF565862),
            ),
            child: const Text(
              'Back to sign in',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignedOutBody() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(alignment: Alignment.centerLeft, child: RecallDeckLogo()),
          const SizedBox(height: 12),
          const Text(
            'Sign in to RecallDeck',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w500,
              height: 26 / 20,
              color: Color(0xFF1B1C22),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Sign in to sync your decks and study progress across devices, '
            'or to publish decks to the community catalog.',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              height: 18 / 13,
              color: Color(0xFF565862),
            ),
          ),
          const SizedBox(height: 20),
          Container(
            height: 40,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFECE9E0),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _ModeSegment(
                    itemKey: const Key('auth_tab_sign_in'),
                    label: 'Sign in',
                    isSelected: !_isSignUpMode,
                    onTap: _isBusy
                        ? null
                        : () => setState(() {
                            _isSignUpMode = false;
                            _errorMessage = null;
                            _infoMessage = null;
                          }),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _ModeSegment(
                    itemKey: const Key('auth_tab_sign_up'),
                    label: 'Create account',
                    isSelected: _isSignUpMode,
                    onTap: _isBusy
                        ? null
                        : () => setState(() {
                            _isSignUpMode = true;
                            _errorMessage = null;
                            _infoMessage = null;
                          }),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (_isSignUpMode) ...[
            TextField(
              key: const Key('auth_display_name_field'),
              controller: _displayNameController,
              enabled: !_isBusy,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Display name (optional)',
                labelStyle: TextStyle(fontSize: 13, color: Color(0xFF565862)),
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Color(0xFFDCD8CC)),
                ),
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Color(0xFF1E50A2), width: 2),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          TextField(
            key: const Key('auth_email_field'),
            controller: _emailController,
            enabled: !_isBusy,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Email',
              labelStyle: TextStyle(fontSize: 13, color: Color(0xFF565862)),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFFDCD8CC)),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF1E50A2), width: 2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('auth_password_field'),
            controller: _passwordController,
            enabled: !_isBusy,
            obscureText: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _isBusy ? null : _handleAuthSubmit(),
            decoration: const InputDecoration(
              labelText: 'Password',
              labelStyle: TextStyle(fontSize: 13, color: Color(0xFF565862)),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFFDCD8CC)),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF1E50A2), width: 2),
              ),
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFDF2F0),
                borderRadius: BorderRadius.circular(6),
                border: const Border(
                  left: BorderSide(color: Color(0xFFBE3119), width: 3),
                ),
              ),
              child: Text(
                _errorMessage!,
                style: const TextStyle(
                  fontSize: 12,
                  height: 17 / 12,
                  color: Color(0xFF8C2312),
                ),
              ),
            ),
          ],
          if (_infoMessage != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFCFE6D9),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                _infoMessage!,
                style: const TextStyle(
                  fontSize: 12,
                  height: 17 / 12,
                  color: Color(0xFF005A30),
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('auth_submit_button'),
            onPressed: _isBusy ? null : _handleAuthSubmit,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1E50A2),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: _isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    _isSignUpMode ? 'Create account' : 'Sign in',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Offline mode works anytime without an account.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Color(0xFF6C6E78)),
          ),
        ],
      ),
    );
  }

  Widget _buildSignedInBody(AuthSession session) {
    final displayName = session.resolvedDisplayName;
    final initial = displayName.isNotEmpty
        ? displayName.substring(0, 1).toUpperCase()
        : '?';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFDCD8CC)),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: Color(0xFFDDE5F3),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initial,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF1E50A2),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1B1C22),
                              ),
                            ),
                          ),
                          if (session.isAdmin) ...[
                            const SizedBox(width: 8),
                            Container(
                              key: const Key('account_admin_badge'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDDE5F3),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'Admin',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF1E50A2),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        session.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF565862),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (widget.syncStateListenable != null ||
              widget.onSyncNow != null) ...[
            const SizedBox(height: 20),
            Container(
              key: const Key('account_cloud_sync_section'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'CLOUD SYNC',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.44,
                      color: Color(0xFF565862),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _CloudSyncCard(
                    syncStateListenable: widget.syncStateListenable,
                    decksListenable: widget.decksListenable,
                    fallbackDecks: widget.decks,
                    onSyncNow: widget.onSyncNow,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          const Text(
            'CREATOR',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.44,
              color: Color(0xFF565862),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFDCD8CC)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _AccountMenuRow(
                  itemKey: const Key('account_publish_deck'),
                  icon: Icons.upload_outlined,
                  title: 'Publish a local deck',
                  subtitle: 'Share cards without SRS history',
                  onTap: () => _openPublishDeck(),
                ),
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFDCD8CC),
                ),
                _AccountMenuRow(
                  itemKey: const Key('account_my_submissions'),
                  icon: Icons.layers_outlined,
                  title: 'My submissions',
                  subtitle: 'Track pending, live, and rejected decks',
                  onTap: _openMySubmissions,
                ),
              ],
            ),
          ),
          if (session.isAdmin) ...[
            const SizedBox(height: 20),
            Container(
              key: const Key('account_moderation_section'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'MODERATION · ADMIN ONLY',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.44,
                      color: Color(0xFF565862),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFDCD8CC)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _AccountMenuRow(
                      itemKey: const Key('account_moderation_queue'),
                      icon: Icons.verified_user_outlined,
                      title: 'Moderation queue',
                      subtitle: 'Review community deck requests',
                      trailing: _pendingModerationCount > 0
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF5E6C8),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '$_pendingModerationCount',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF8A5300),
                                ),
                              ),
                            )
                          : null,
                      onTap: _openModerationQueue,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          OutlinedButton(
            key: const Key('account_sign_out'),
            onPressed: _isBusy ? null : _handleSignOut,
            style: OutlinedButton.styleFrom(
              backgroundColor: const Color(0xFFFDF2F0),
              foregroundColor: const Color(0xFFBE3119),
              side: const BorderSide(color: Color(0xFFF6D7D2)),
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              'Sign out',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

class _CloudSyncCard extends StatelessWidget {
  const _CloudSyncCard({
    required this.syncStateListenable,
    required this.decksListenable,
    required this.fallbackDecks,
    required this.onSyncNow,
  });

  final ValueListenable<CloudSyncUiState>? syncStateListenable;
  final ValueListenable<List<Deck>>? decksListenable;
  final List<Deck> fallbackDecks;
  final Future<void> Function()? onSyncNow;

  @override
  Widget build(BuildContext context) {
    final stateListenable = syncStateListenable;
    if (stateListenable == null) {
      return _buildWithState(
        const CloudSyncUiState(phase: CloudSyncPhase.idle),
      );
    }
    return ValueListenableBuilder<CloudSyncUiState>(
      valueListenable: stateListenable,
      builder: (context, state, _) => _buildWithState(state),
    );
  }

  Widget _buildWithState(CloudSyncUiState state) {
    final decksSource = decksListenable;
    if (decksSource == null) {
      return _buildCard(state, fallbackDecks);
    }
    return ValueListenableBuilder<List<Deck>>(
      valueListenable: decksSource,
      builder: (context, decks, _) => _buildCard(state, decks),
    );
  }

  Widget _buildCard(CloudSyncUiState state, List<Deck> decks) {
    final backupSummary =
        '${deckSummary(decks.length, totalCardsCount(decks))} backed up';
    final (
      IconData icon,
      Color iconColor,
      String title,
      String subtitle,
      String pillLabel,
      Color pillBg,
      Color pillFg,
    ) = switch (state.phase) {
      CloudSyncPhase.syncing => (
        Icons.sync,
        const Color(0xFF1E50A2),
        'Syncing...',
        backupSummary,
        'Syncing changes',
        const Color(0xFFDDE5F3),
        const Color(0xFF1E50A2),
      ),
      CloudSyncPhase.offline => (
        Icons.cloud_off_outlined,
        const Color(0xFF565862),
        'Offline · saved on device',
        backupSummary,
        state.pendingChanges > 0
            ? '${state.pendingChanges} pending'
            : 'Waiting to connect',
        const Color(0xFFECE9E0),
        const Color(0xFF565862),
      ),
      CloudSyncPhase.error => (
        Icons.error_outline,
        const Color(0xFFBE3119),
        'Sync failed',
        (state.lastError != null && state.lastError!.trim().isNotEmpty)
            ? state.lastError!
            : backupSummary,
        'Retry needed',
        const Color(0xFFFDF2F0),
        const Color(0xFFBE3119),
      ),
      CloudSyncPhase.synced when state.lastSyncedAt != null => (
        Icons.cloud_done,
        const Color(0xFF00763F),
        'Online · ${formatSyncAgo(state.lastSyncedAt!)}',
        backupSummary,
        state.pendingChanges > 0
            ? '${state.pendingChanges} pending'
            : 'All changes synced',
        state.pendingChanges > 0
            ? const Color(0xFFF5E6C8)
            : const Color(0xFFE8F5EE),
        state.pendingChanges > 0
            ? const Color(0xFF8A5300)
            : const Color(0xFF00763F),
      ),
      _ => (
        Icons.cloud_done,
        const Color(0xFF00763F),
        'Online · ready to sync',
        backupSummary,
        state.pendingChanges > 0
            ? '${state.pendingChanges} pending'
            : 'Ready to sync',
        state.pendingChanges > 0
            ? const Color(0xFFF5E6C8)
            : const Color(0xFFDDE5F3),
        state.pendingChanges > 0
            ? const Color(0xFF8A5300)
            : const Color(0xFF1E50A2),
      ),
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDCD8CC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 24, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      key: const Key('account_sync_status_title'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF1B1C22),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      key: const Key('account_sync_backup_summary'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF565862),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  key: const Key('account_sync_pill'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: pillBg,
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: pillFg,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          pillLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: pillFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('account_sync_now_button'),
                onPressed: (state.isSyncing || onSyncNow == null)
                    ? null
                    : () => onSyncNow!(),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1E50A2),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Text(
                  state.isSyncing ? 'Syncing...' : 'Sync now',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeSegment extends StatelessWidget {
  const _ModeSegment({
    required this.itemKey,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final Key itemKey;
  final String label;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: itemKey,
      color: isSelected ? const Color(0xFF1E50A2) : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Center(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isSelected ? Colors.white : const Color(0xFF565862),
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountMenuRow extends StatelessWidget {
  const _AccountMenuRow({
    required this.itemKey,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    required this.onTap,
  });

  final Key itemKey;
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: itemKey,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 24, color: const Color(0xFF1E50A2)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF1B1C22),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF565862),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing ??
                const Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: Color(0xFF6C6E78),
                ),
          ],
        ),
      ),
    );
  }
}
