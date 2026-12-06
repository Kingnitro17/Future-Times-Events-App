import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../data/services/connectivity_service.dart';

class ConnectivityBanner extends StatelessWidget {
  const ConnectivityBanner({super.key, required this.service});
  final ConnectivityService service;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: service,
        builder: (context, _) => !service.isOffline
            ? const SizedBox.shrink()
            : Material(
                color: AppColors.text,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                    child: Row(children: [
                      const Icon(Icons.cloud_off_rounded,
                          size: 16, color: Colors.white),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text('Offline mode · showing saved content',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700)),
                      ),
                    ]),
                  ),
                ),
              ),
      );
}
