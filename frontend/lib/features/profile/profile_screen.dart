import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/localization/app_language.dart';
import '../../core/network/api_failure.dart';
import '../../core/network/single_flight.dart';
import '../../core/widgets/avatar_image.dart';
import '../../core/preferences/distance_preference.dart';
import '../onboarding/onboarding_screen.dart';
import 'profile_service.dart';
import 'participation_indicator.dart';
import 'user_profile.dart';
import 'volunteer_progress_card.dart';

class _PhotoValidationException implements Exception {
  const _PhotoValidationException({required this.tooLarge});
  final bool tooLarge;
}

class ProfileScreen extends StatefulWidget {
  // Optional dependencies for automated testing.
  final ProfileService? profileService;
  final Future<void> Function()? signOutAction;

  const ProfileScreen({super.key, this.profileService, this.signOutAction});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final ProfileService _service;
  late final bool _ownsService;

  final TextEditingController _nameController = TextEditingController();

  UserProfile? _profile;
  Future<VolunteerProgress?>? _volunteerProgress;
  String? _featuredBadge;
  Uint8List? _photo;
  bool _loadingPhoto = false;
  final _profileFlight = SingleFlight<void>();
  final _participationFlights = <String, SingleFlight<int>>{};
  bool _refreshing = false;
  bool _updatingPhoto = false;
  int _photoGeneration = 0;
  static const _maxPhotoBytes = 256 * 1024;

  Future<void> _loadPhoto(String userId) async {
    final generation = ++_photoGeneration;
    setState(() => _loadingPhoto = true);
    try {
      final photo = await _service.getPhoto();
      if (!mounted ||
          _profile?.id != userId ||
          generation != _photoGeneration) {
        return;
      }
      setState(() => _photo = photo);
    } catch (_) {
      // The photo can be retried separately from other profile settings.
    } finally {
      if (mounted && _profile?.id == userId && generation == _photoGeneration) {
        setState(() => _loadingPhoto = false);
      }
    }
  }

  Future<int> _loadParticipation(String userId) => _participationFlights
      .putIfAbsent(userId, () => SingleFlight<int>())
      .run(() => _service.getParticipation(userId));

  Future<void> _updatePhoto({required bool remove}) async {
    final userId = _profile?.id;
    if (userId == null || _updatingPhoto) return;
    setState(() => _updatingPhoto = true);
    try {
      Uint8List? photo;
      if (remove) {
        await _service.removePhoto();
      } else {
        final picked = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 384,
          maxHeight: 384,
          imageQuality: 80,
          requestFullMetadata: false,
        );
        if (picked == null || !mounted || _profile?.id != userId) return;
        if (await picked.length() > _maxPhotoBytes) {
          if (!mounted || _profile?.id != userId) return;
          throw const _PhotoValidationException(tooLarge: true);
        }
        final bytes = await picked.readAsBytes();
        if (bytes.isEmpty || bytes.length > _maxPhotoBytes) {
          if (!mounted || _profile?.id != userId) return;
          throw const _PhotoValidationException(tooLarge: false);
        }
        if (!mounted || _profile?.id != userId) return;
        photo = await _service.uploadPhoto(bytes);
      }
      if (!mounted || _profile?.id != userId) return;
      ++_photoGeneration;
      setState(() {
        _photo = photo;
        _loadingPhoto = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            remove
                ? AppStrings.of(context).profilePhotoRemoved
                : AppStrings.of(context).profilePhotoUpdated,
          ),
        ),
      );
    } catch (error) {
      if (mounted && _profile?.id == userId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(switch (error) {
              _PhotoValidationException(tooLarge: true) => AppStrings.of(
                context,
              ).profileSmallerPhoto,
              _PhotoValidationException() => AppStrings.of(
                context,
              ).profileSupportedPhoto,
              _ => AppStrings.of(context).apiErrorMessage(
                error,
                fallback: AppStrings.of(context).profilePhotoUpdateFailed,
              ),
            }),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingPhoto = false);
    }
  }

  String? _error;

  bool _loading = true;
  bool _saving = false;
  bool _editing = false;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();

    _ownsService = widget.profileService == null;
    _service = widget.profileService ?? ProfileService();

    _loadProfile();
  }

  /// Retrieves the authenticated user's profile.
  Future<void> _loadProfile() {
    // Prevent refresh from overwriting unsaved changes.
    if (!mounted || _editing || _saving || _signingOut || _updatingPhoto) {
      return Future<void>.value();
    }
    return _profileFlight.run(_fetchProfile);
  }

  Future<void> _fetchProfile() async {
    setState(() {
      _refreshing = true;
      _loading = true;
      _error = null;
    });

    try {
      final profile = await _service.getProfile();

      if (!mounted) return;

      final volunteerProgress = _service
          .getVolunteerProgress()
          .then<VolunteerProgress?>(
            (progress) => progress,
            onError: (Object _) => null,
          );
      setState(() {
        if (_profile?.id != profile.id) {
          _featuredBadge = null;
          _photo = null;
        }
        _profile = profile;
        _volunteerProgress = volunteerProgress;
        _loading = false;
        _nameController.text = profile.displayName;
        _editing = false;
      });
      // The core profile remains usable while optional reads finish, but a
      // repeated refresh joins this operation rather than fetching them again.
      await Future.wait<void>([
        _loadPhoto(profile.id),
        volunteerProgress.then<void>((_) {}),
      ]);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = AppStrings.of(context).apiErrorMessage(
          error,
          fallback: AppStrings.of(context).profileLoadFailed,
        );
        if (error is RequestApiException &&
            [401, 403, 404].contains(error.statusCode)) {
          ++_photoGeneration;
          _profile = null;
          _photo = null;
          _loadingPhoto = false;
          _volunteerProgress = null;
          _featuredBadge = null;
          _nameController.clear();
        }
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  /// Updates the authenticated user's display name.
  Future<void> _saveProfile() async {
    if (_saving || _signingOut || !_editing) return;

    final name = _nameController.text.trim();

    if (name.isEmpty || name.length > 100) {
      setState(() {
        _error = AppStrings.of(context).profileNameInvalid;
      });

      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final profile = await _service.updateDisplayName(name);

      if (!mounted) return;

      setState(() {
        _profile = profile;
        _nameController.text = profile.displayName;
        _editing = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).profileSaveSuccess)),
      );
    } catch (error) {
      if (!mounted) return;

      // Preserve the entered display name after a failure.
      setState(() {
        _error = AppStrings.of(context).apiErrorMessage(error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  /// Enables profile editing.
  void _startEditing() {
    if (_loading || _saving || _signingOut) return;

    setState(() {
      _editing = true;
      _error = null;
    });
  }

  /// Discards unsaved profile changes.
  void _cancelEditing() {
    if (_saving || _signingOut) return;

    final profile = _profile;

    if (profile == null) return;

    setState(() {
      _editing = false;
      _error = null;
      _nameController.text = profile.displayName;
    });
  }

  /// CCVO-70: Signs out of the authenticated session.
  Future<void> _signOut() async {
    if (_signingOut || _saving || _loading || _updatingPhoto) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(AppStrings.of(dialogContext).profileSignOutTitle),
          content: Text(
            _editing
                ? AppStrings.of(dialogContext).profileUnsavedSignOut
                : AppStrings.of(dialogContext).profileConfirmSignOut,
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: Text(AppStrings.of(dialogContext).cancel),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: Text(AppStrings.of(dialogContext).signOut),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true || _signingOut || _saving) {
      return;
    }

    setState(() {
      _signingOut = true;
      _error = null;
    });

    try {
      final signOutAction = widget.signOutAction;

      if (signOutAction != null) {
        await signOutAction();
      } else {
        await Supabase.instance.client.auth.signOut();
      }

      // AuthGate handles the authenticated route transition.
      // Do not manually push another authentication screen.
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _error = AppStrings.of(context).profileSignOutFailed;
      });
    } finally {
      if (mounted) {
        setState(() {
          _signingOut = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();

    if (_ownsService) {
      _service.dispose();
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final theme = Theme.of(context);
    final strings = AppStrings.of(context);

    return PopScope(
      canPop: !_saving && !_signingOut && !_updatingPhoto,
      child: Scaffold(
        appBar: AppBar(
          title: Text(strings.settings),
          actions: [
            IconButton(
              tooltip: strings.refreshProfile,
              onPressed:
                  _refreshing ||
                      _loading ||
                      _saving ||
                      _editing ||
                      _signingOut ||
                      _updatingPhoto
                  ? null
                  : _loadProfile,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadProfile,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(24),
                  children: [
                    // Profile avatar.
                    FutureBuilder<VolunteerProgress?>(
                      future: _volunteerProgress,
                      builder: (context, snapshot) {
                        final badges =
                            snapshot.data?.badgeLabels ?? const <String>[];
                        final badge = badges.contains(_featuredBadge)
                            ? _featuredBadge
                            : badges.lastOrNull;
                        final colors = theme.colorScheme;
                        return Center(
                          child: Semantics(
                            label: badge == null
                                ? strings.profileAvatar
                                : strings.volunteerAvatarBadge(badge),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: badge == null
                                          ? Colors.transparent
                                          : colors.primary,
                                      width: 3,
                                    ),
                                  ),
                                  child: CircleAvatar(
                                    radius: 42,
                                    foregroundImage: _photo == null
                                        ? null
                                        : avatarImage(
                                            _photo!,
                                            radius: 42,
                                            devicePixelRatio:
                                                MediaQuery.devicePixelRatioOf(
                                                  context,
                                                ),
                                          ),
                                    onForegroundImageError: _photo == null
                                        ? null
                                        : (_, _) {},
                                    child: const Icon(
                                      Icons.person_outline,
                                      size: 44,
                                    ),
                                  ),
                                ),
                                if (badge != null)
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: CircleAvatar(
                                      radius: 15,
                                      backgroundColor: colors.primary,
                                      foregroundColor: colors.onPrimary,
                                      child: const Icon(
                                        Icons.workspace_premium,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    if (profile != null && _loadingPhoto)
                      Text(
                        strings.profilePhotoLoading,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    if (profile != null)
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: _updatingPhoto || _signingOut
                                ? null
                                : () => _updatePhoto(remove: false),
                            child: Text(
                              _photo == null
                                  ? strings.profileUploadPhoto
                                  : strings.profileChangePhoto,
                            ),
                          ),
                          if (_photo != null)
                            TextButton(
                              onPressed: _updatingPhoto || _signingOut
                                  ? null
                                  : () => _updatePhoto(remove: true),
                              child: Text(strings.profileRemovePhoto),
                            ),
                        ],
                      ),
                    if (profile != null)
                      Text(
                        strings.profilePhotoHint,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),

                    const SizedBox(height: 24),

                    Text(
                      strings.manageAccount,
                      style: theme.textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 8),

                    Text(
                      strings.accountDescription,
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 24),

                    // Inline error message.
                    if (_error != null) ...[
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),

                      const SizedBox(height: 16),
                    ],

                    // Profile loading failure.
                    if (profile == null) ...[
                      Text(strings.profileLoadFailed),

                      const SizedBox(height: 12),

                      FilledButton(
                        onPressed: _signingOut ? null : _loadProfile,
                        child: Text(strings.profileTryAgain),
                      ),
                    ] else ...[
                      // Display name.
                      TextField(
                        key: const Key('profile-display-name'),
                        controller: _nameController,
                        enabled: _editing && !_saving && !_signingOut,
                        maxLength: 100,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) {
                          if (_editing && !_saving && !_signingOut) {
                            _saveProfile();
                          }
                        },
                        decoration: InputDecoration(
                          labelText: strings.displayName,
                          prefixIcon: Icon(Icons.badge_outlined),
                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(height: 12),

                      // Email address is read-only.
                      TextFormField(
                        key: ValueKey('profile-email-${profile.email}'),
                        initialValue: profile.email,
                        readOnly: true,
                        decoration: InputDecoration(
                          labelText: strings.profileEmail,
                          prefixIcon: Icon(Icons.email_outlined),
                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Account role.
                      ListTile(
                        leading: const Icon(Icons.verified_user_outlined),
                        title: Text(strings.accountRole),
                        subtitle: Text(profile.role),
                      ),

                      // Account status.
                      ListTile(
                        leading: const Icon(Icons.info_outline),
                        title: Text(strings.accountStatus),
                        subtitle: Text(profile.status),
                      ),
                      ParticipationIndicator(
                        key: ValueKey('participation-${profile.id}'),
                        load: () => _loadParticipation(profile.id),
                      ),
                      FutureBuilder<VolunteerProgress?>(
                        future: _volunteerProgress,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return ListTile(
                              title: Text(strings.profileVolunteerLoading),
                            );
                          }
                          final progress = snapshot.data;
                          if (snapshot.hasError || progress == null) {
                            return ListTile(
                              title: Text(strings.profileVolunteerUnavailable),
                            );
                          }
                          return VolunteerProgressCard(
                            progress: progress,
                            featuredBadge: _featuredBadge,
                            onBadgeSelected: (badge) =>
                                setState(() => _featuredBadge = badge),
                          );
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.badge_outlined),
                        title: Text(strings.profileIdentityVerification),
                        subtitle: Text(
                          strings.profileVerificationStatus(
                            _service.isEmailConfirmed,
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Save or edit profile.
                      if (_editing)
                        FilledButton.icon(
                          key: const Key('save-profile'),
                          onPressed: _saving || _signingOut
                              ? null
                              : _saveProfile,
                          icon: _saving
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save_outlined),
                          label: Text(
                            _saving
                                ? strings.profileSaving
                                : strings.saveChanges,
                          ),
                        )
                      else
                        FilledButton.icon(
                          key: const Key('edit-profile'),
                          onPressed: _signingOut ? null : _startEditing,
                          icon: const Icon(Icons.edit_outlined),
                          label: Text(strings.editProfile),
                        ),

                      // Cancel editing.
                      if (_editing)
                        TextButton(
                          key: const Key('cancel-profile-edit'),
                          onPressed: _saving || _signingOut
                              ? null
                              : _cancelEditing,
                          child: Text(strings.cancel),
                        ),
                    ],

                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 16),

                    // CCVO-82: Language selection is independent of profile API availability.
                    Text(strings.language, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Text(strings.languageHint),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      key: const Key('app-language-selector'),
                      initialValue:
                          AppLanguageScope.maybeOf(context)
                              ?.locale
                              .languageCode ??
                          'en',
                      decoration: InputDecoration(labelText: strings.language),
                      items: [
                        DropdownMenuItem(
                          value: 'en',
                          child: Text(strings.english),
                        ),
                        DropdownMenuItem(
                          value: 'es',
                          child: Text(strings.spanishLabel),
                        ),
                      ],
                      onChanged: (code) {
                        if (code != null) {
                          AppLanguageScope.maybeOf(context)?.select(code);
                        }
                      },
                    ),
                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 16),

                    if (DistancePreferenceScope.maybeOf(context) != null) ...[
                      DropdownButtonFormField<DistanceUnit>(
                        key: ValueKey(
                          'distance-unit-${strings.distanceUnit.name}',
                        ),
                        initialValue: strings.distanceUnit,
                        decoration: InputDecoration(
                          labelText: strings.distanceUnits,
                        ),
                        items: [
                          DropdownMenuItem(
                            value: DistanceUnit.kilometers,
                            child: Text(strings.kilometers),
                          ),
                          DropdownMenuItem(
                            value: DistanceUnit.miles,
                            child: Text(strings.miles),
                          ),
                        ],
                        onChanged: (unit) {
                          if (unit != null) {
                            DistancePreferenceScope.maybeOf(context)
                                ?.select(unit);
                          }
                        },
                      ),
                      const SizedBox(height: 24),
                      const Divider(),
                      const SizedBox(height: 16),
                    ],
                    ListTile(
                      key: const Key('view-app-tutorial'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.school_outlined),
                      title: Text(strings.onboardingReplay),
                      subtitle: Text(strings.onboardingReplayHint),
                      trailing: const Icon(Icons.chevron_right),
                      enabled:
                          !_saving &&
                          !_signingOut &&
                          !_updatingPhoto &&
                          !_editing,
                      onTap: () {
                        Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (routeContext) => OnboardingScreen(
                              allowRoutePop: true,
                              onFinished: () =>
                                  Navigator.of(routeContext).pop(),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 16),

                    // Account session management.
                    Text(
                      strings.accountSession,
                      style: theme.textTheme.titleLarge,
                    ),

                    const SizedBox(height: 8),

                    Text(strings.profileSignOutHint),

                    const SizedBox(height: 16),

                    // CCVO-70: Sign-out control.
                    OutlinedButton.icon(
                      key: const Key('account-sign-out'),
                      onPressed: _saving || _signingOut || _updatingPhoto
                          ? null
                          : _signOut,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      icon: _signingOut
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.logout),
                      label: Text(
                        _signingOut
                            ? strings.profileSigningOut
                            : strings.signOut,
                      ),
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
      ),
    );
  }
}
