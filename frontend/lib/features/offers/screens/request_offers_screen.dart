import 'package:flutter/material.dart';

import '../../../core/localization/app_language.dart';
import '../../messaging/screens/private_conversation_screen.dart';
import '../../messaging/services/message_service.dart';
import '../../profile/member_card.dart';
import '../../requests/services/request_service.dart';

import '../models/help_offer.dart';
import '../services/offer_service.dart';

class RequestOffersScreen extends StatefulWidget {
  const RequestOffersScreen({
    super.key,
    required this.requestId,
    required this.requestOwnerId,
    required this.currentUserId,
    required this.repository,
    this.messageRepository,
    this.api,
    this.isClosed = false,
  });

  final String requestId;
  final String requestOwnerId;
  final String currentUserId;
  final OfferRepository repository;
  final MessageRepository? messageRepository;
  final RequestService? api;
  final bool isClosed;

  @override
  State<RequestOffersScreen> createState() => _RequestOffersScreenState();
}

class _RequestOffersScreenState extends State<RequestOffersScreen> {
  final TextEditingController _messageController = TextEditingController();

  List<HelpOffer> _offers = [];
  final _memberPreviews = <String, Future<MemberCard?>>{};
  HelpOffer? _myOffer;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  bool _loadFailed = false;

  bool get _isOwner => widget.currentUserId == widget.requestOwnerId;
  bool get _canOpenConversation =>
      widget.messageRepository != null || widget.api != null;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
      _loadFailed = false;
    });

    try {
      if (_isOwner) {
        final offers = await widget.repository.getRequestOffers(
          requestId: widget.requestId,
          requesterId: widget.currentUserId,
          requestOwnerId: widget.requestOwnerId,
        );

        if (!mounted) return;
        setState(() {
          _offers = offers;
          _memberPreviews.clear();
        });
      } else {
        final offer = await widget.repository.getMyOffer(
          requestId: widget.requestId,
          helperId: widget.currentUserId,
        );

        if (!mounted) return;
        setState(() => _myOffer = offer);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadFailed = true;
        _error = AppStrings.of(context).apiErrorMessage(error);
        if (error is RequestApiException &&
            [401, 403, 404].contains(error.statusCode)) {
          _offers = [];
          _myOffer = null;
          _memberPreviews.clear();
        }
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _submitOffer() async {
    if (_busy || _loading || _loadFailed || widget.isClosed) return;

    if (_messageController.text.trim().isEmpty) {
      setState(
        () =>
            _error = AppStrings.of(context)
                .apiFailureMessage(ApiFailure.invalidInput),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await widget.repository.submitOffer(
        requestId: widget.requestId,
        requestOwnerId: widget.requestOwnerId,
        helperId: widget.currentUserId,
        message: _messageController.text,
      );

      if (!mounted) return;
      await _refresh();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = AppStrings.of(context).apiErrorMessage(error);
        if (error is RequestApiException &&
            [401, 403, 404].contains(error.statusCode)) {
          _loadFailed = true;
          _offers = [];
          _myOffer = null;
          _memberPreviews.clear();
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _acceptOffer(HelpOffer offer) async {
    if (_busy || _loading || _loadFailed || widget.isClosed) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await widget.repository.acceptOffer(
        requestId: widget.requestId,
        offerId: offer.id,
        requesterId: widget.currentUserId,
        requestOwnerId: widget.requestOwnerId,
      );

      if (!mounted) return;
      await _refresh();
    } catch (error) {
      if (!mounted) return;
      // Refresh rather than automatically replay an uncertain acceptance.
      final failure = ApiFailure.fromError(error);
      await _refresh();
      if (!mounted || _loadFailed) return;
      setState(
        () => _error = AppStrings.of(context).apiFailureMessage(failure),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openConversation(HelpOffer offer) async {
    if (offer.status != OfferStatus.accepted) return;

    final api = widget.api;
    final repository =
        widget.messageRepository ??
        (api == null
            ? null
            : ApiMessageRepository(
                api,
                receiverId: _isOwner ? offer.helperId : widget.requestOwnerId,
              ));
    if (repository == null) return;

    if (widget.currentUserId != widget.requestOwnerId &&
        widget.currentUserId != offer.helperId) {
      return;
    }

    if (repository is MockMessageRepository) {
      repository.configureConversation(
        requestId: widget.requestId,
        requesterId: widget.requestOwnerId,
        acceptedHelperId: offer.helperId,
        isClosed: widget.isClosed,
      );
    }

    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PrivateConversationScreen(
          requestId: widget.requestId,
          currentUserId: widget.currentUserId,
          repository: repository,
          isClosed: widget.isClosed,
          loadOtherMember: api == null
              ? null
              : () => MemberCard.load(
                  api,
                  widget.requestId,
                  _isOwner ? offer.helperId : widget.requestOwnerId,
                ),
        ),
      ),
    );
  }

  String _statusLabel(OfferStatus status) {
    final strings = AppStrings.of(context);
    switch (status) {
      case OfferStatus.pending:
        return strings.offerPending;
      case OfferStatus.accepted:
        return strings.offerAccepted;
      case OfferStatus.declined:
        return strings.offerDeclined;
      case OfferStatus.withdrawn:
        return strings.offerWithdrawn;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isOwner
              ? AppStrings.of(context).incomingOffers
              : AppStrings.of(context).offerToHelp,
        ),
        actions: [
          IconButton(
            tooltip: AppStrings.of(context).refreshOffers,
            onPressed: _busy || _loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                if (!_busy && !_loading) await _refresh();
              },
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        _error!,
                        key: const Key('offer-error'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  if (_loadFailed)
                    OutlinedButton(
                      onPressed: _busy ? null : _refresh,
                      child: Text(AppStrings.of(context).retry),
                    )
                  else if (_isOwner)
                    _buildOwnerView()
                  else
                    _buildHelperView(),
                ],
              ),
            ),
    );
  }

  Widget _buildHelperView() {
    final offer = _myOffer;

    if (widget.isClosed && offer == null) {
      return Text(AppStrings.of(context).offersClosedNew);
    }

    if (offer != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppStrings.of(context).yourOffer,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Text(
                AppStrings.of(context).offerStatus(_statusLabel(offer.status)),
              ),
              const SizedBox(height: 12),
              Text(offer.message),
              if (widget.isClosed) ...[
                const SizedBox(height: 12),
                Text(AppStrings.of(context).offersClosedHistory),
              ],
              if (offer.status == OfferStatus.accepted) ...[
                const SizedBox(height: 16),
                Text(AppStrings.of(context).yourOfferAccepted),
                if (_canOpenConversation) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const Key('open-helper-conversation'),
                    onPressed: () => _openConversation(offer),
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: Text(AppStrings.of(context).openOfferConversation),
                  ),
                ],
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppStrings.of(context).offerToHelp,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Text(AppStrings.of(context).offerHelpHint),
        const SizedBox(height: 16),
        TextField(
          key: const Key('offer-message'),
          controller: _messageController,
          maxLines: 4,
          maxLength: 500,
          decoration: InputDecoration(
            labelText: AppStrings.of(context).offerYourMessage,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('submit-offer'),
          onPressed: _busy ? null : _submitOffer,
          child: Text(
            _busy
                ? AppStrings.of(context).offerSubmitting
                : AppStrings.of(context).submitOffer,
          ),
        ),
      ],
    );
  }

  Widget _buildOwnerView() {
    if (_offers.isEmpty) {
      return Text(AppStrings.of(context).noOffers);
    }

    final hasAccepted = _offers.any(
      (offer) => offer.status == OfferStatus.accepted,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.isClosed) ...[
          Text(AppStrings.of(context).offersClosedExisting),
          const SizedBox(height: 12),
        ],
        Text(
          AppStrings.of(context).incomingOffers,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        for (final (index, offer) in _offers.indexed)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (offer.helperDisplayName != null && widget.api != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: FutureBuilder<MemberCard?>(
                        future: _memberPreviews.putIfAbsent(
                          offer.helperId,
                          () =>
                              MemberCard.load(
                                widget.api!,
                                widget.requestId,
                                offer.helperId,
                              ).then<MemberCard?>(
                                (card) => card,
                                onError: (Object _) => null,
                              ),
                        ),
                        builder: (context, snapshot) => MemberAvatar(
                          name: offer.helperDisplayName!,
                          photo: snapshot.data?.photo,
                          badgeCount: snapshot.data?.badges.length ?? 0,
                        ),
                      ),
                      title: Text(offer.helperDisplayName!),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => showMemberCard(
                        context,
                        MemberCard.load(
                          widget.api!,
                          widget.requestId,
                          offer.helperId,
                        ),
                      ),
                    )
                  else
                    Text(
                      AppStrings.of(context).offerNumber(index + 1),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  const SizedBox(height: 8),
                  Text(offer.message),
                  const SizedBox(height: 8),
                  Text(
                    AppStrings.of(context)
                        .offerStatus(_statusLabel(offer.status)),
                  ),
                  if (offer.status == OfferStatus.accepted &&
                      _canOpenConversation) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: Key('open-owner-conversation-${offer.id}'),
                      onPressed: () => _openConversation(offer),
                      icon: const Icon(Icons.chat_bubble_outline),
                      label: Text(AppStrings.of(context).openOfferConversation),
                    ),
                  ],
                  if (offer.status == OfferStatus.pending &&
                      !hasAccepted &&
                      !widget.isClosed) ...[
                    const SizedBox(height: 12),
                    FilledButton(
                      key: Key('accept-${offer.id}'),
                      onPressed: _busy ? null : () => _acceptOffer(offer),
                      child: Text(AppStrings.of(context).acceptOffer),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}
