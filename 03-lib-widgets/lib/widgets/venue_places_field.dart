import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../theme/app_theme.dart';
import '../utils/places_autocomplete.dart';
import '../utils/venue_maps.dart';
import '../utils/venue_text.dart';
import 'keyboard_safe.dart';

/// Venue field with address autocomplete. A hall name on its own is treated
/// as a Mumbai venue. Picking a suggestion fills the name and a Maps link.
class VenuePlacesField extends StatefulWidget {
  final TextEditingController location;
  final TextEditingController mapsUrl;
  final InputDecoration Function(String label, String? hint)? decoration;
  final String fieldLabel;
  final bool isRequired;
  final ValueChanged<PlaceSuggestion>? onPlaceSelected;

  const VenuePlacesField({
    super.key,
    required this.location,
    required this.mapsUrl,
    this.decoration,
    this.fieldLabel = 'Venue / location *',
    this.isRequired = true,
    this.onPlaceSelected,
  });

  @override
  State<VenuePlacesField> createState() => _VenuePlacesFieldState();
}

class _VenuePlacesFieldState extends State<VenuePlacesField> {
  final _focus = FocusNode();
  Timer? _debounce;
  List<PlaceSuggestion> _suggestions = const [];
  bool _loading = false;
  String? _error;
  bool _pickedFromSuggestions = false;

  bool get _placesOn => placesAutocompleteSupported;

  @override
  void initState() {
    super.initState();
    widget.location.addListener(_onLocationChanged);
    _focus.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.location.removeListener(_onLocationChanged);
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (_focus.hasFocus) return;
    _commitTypedVenue();
    if (!mounted) return;
    setState(() => _suggestions = const []);
  }

  void _commitTypedVenue() {
    final raw = widget.location.text.trim();
    if (raw.length < 2 || isOutsideIndiaVenueText(raw)) return;
    final normalized = normalizeVenueName(raw);
    if (normalized != widget.location.text) {
      _pickedFromSuggestions = true;
      widget.location.text = normalized;
      widget.location.selection = TextSelection.collapsed(
        offset: widget.location.text.length,
      );
    }
    if (widget.mapsUrl.text.trim().isEmpty) {
      widget.mapsUrl.text = VenueMaps.searchUrl(normalized);
    }
  }

  void _onLocationChanged() {
    if (_pickedFromSuggestions) {
      _pickedFromSuggestions = false;
      return;
    }
    if (!_placesOn) return;
    _debounce?.cancel();
    final q = widget.location.text.trim();
    if (q.length < 2) {
      setState(() {
        _suggestions = const [];
        _loading = false;
        _error = null;
      });
      return;
    }
    setState(() => _loading = true);
    _debounce = Timer(const Duration(milliseconds: 280), () {
      unawaited(_search(q));
    });
  }

  Future<void> _search(String q) async {
    try {
      final results = await fetchPlaceSuggestions(
        q,
        apiKey: AppConfig.googleMapsApiKey,
      );
      if (!mounted || widget.location.text.trim() != q) return;
      setState(() {
        _suggestions = results;
        _loading = false;
        _error = results.isEmpty ? lastPlacesError : null;
      });
      if (results.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          scrollFocusedFieldIntoView(context);
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _suggestions = const [];
        _loading = false;
        _error = lastPlacesError ??
            'Maps suggestions unavailable — type the hall name. It will be saved in Mumbai.';
      });
    }
  }

  void _select(PlaceSuggestion place) {
    final label = clipVenueName(
      place.description.trim().isNotEmpty
          ? place.description.trim()
          : place.mainText.trim(),
    );
    _pickedFromSuggestions = true;
    widget.location.text = label;
    widget.location.selection = TextSelection.collapsed(offset: label.length);
    widget.mapsUrl.text = place.mapsUrl;
    widget.onPlaceSelected?.call(place);
    setState(() {
      _suggestions = const [];
      _loading = false;
      _error = null;
    });
    _focus.unfocus();
  }

  InputDecoration _decoration() {
    final hint = 'e.g. Khar Gymkhana — Mumbai is added if you leave the city out';
    final base = widget.decoration?.call(widget.fieldLabel, hint) ??
        InputDecoration(
          labelText: widget.fieldLabel,
          hintText: hint,
          border: const OutlineInputBorder(),
        );
    return base.copyWith(
      prefixIcon: const Icon(Icons.place_outlined),
      suffixIcon: _loading
          ? const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : (_placesOn
              ? Icon(Icons.search, color: AppColors.textSecondary)
              : null),
    );
  }

  String? _validate(String? v) {
    final text = v?.trim() ?? '';
    if (widget.isRequired && text.length < 2) return 'Enter the venue name';
    if (text.isEmpty) return null;
    if (isOutsideIndiaVenueText(text)) {
      return 'Use a venue in India. Most events are in Mumbai.';
    }
    if (text.length > venueNameMaxLength) {
      return 'Keep the venue under $venueNameMaxLength characters';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: widget.location,
          focusNode: _focus,
          textCapitalization: TextCapitalization.words,
          decoration: _decoration(),
          onTap: () => scrollFocusedFieldIntoView(context),
          validator: _validate,
        ),
        if (_suggestions.isNotEmpty) ...[
          const SizedBox(height: 6),
          Material(
            elevation: 2,
            borderRadius: BorderRadius.circular(12),
            color: AppColors.surface,
            child: ListView.separated(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _suggestions.length.clamp(0, 6),
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final place = _suggestions[i];
                return ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.location_on_outlined,
                    color: AppColors.court,
                  ),
                  title: Text(
                    place.mainText,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                  subtitle: place.secondaryText.isEmpty
                      ? null
                      : Text(
                          place.secondaryText,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                  onTap: () => _select(place),
                );
              },
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 6),
          Text(
            _error!,
            style: TextStyle(
              color: AppColors.orange,
              fontSize: 12,
              height: 1.35,
            ),
          ),
        ] else ...[
          const SizedBox(height: 6),
          Text(
            'Mumbai venues come up first. Type a hall name, or pick a suggestion. '
            'Add the city if it is outside Mumbai.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
        ],
      ],
    );
  }
}
