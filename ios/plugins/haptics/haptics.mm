#import <UIKit/UIKit.h>

#include "haptics.h"

// Генератор «щелчка» держим живым: prepare() перед серией тиков убирает
// задержку первого из них.
static UISelectionFeedbackGenerator *selection_generator = nil;

void GodotHaptics::_bind_methods() {
	ClassDB::bind_method(D_METHOD("prepare"), &GodotHaptics::prepare);
	ClassDB::bind_method(D_METHOD("selection"), &GodotHaptics::selection);
	ClassDB::bind_method(D_METHOD("impact", "strength"), &GodotHaptics::impact);

	BIND_ENUM_CONSTANT(STRENGTH_LIGHT);
	BIND_ENUM_CONSTANT(STRENGTH_MEDIUM);
	BIND_ENUM_CONSTANT(STRENGTH_HEAVY);
	BIND_ENUM_CONSTANT(STRENGTH_SOFT);
	BIND_ENUM_CONSTANT(STRENGTH_RIGID);
}

static void run_on_main(dispatch_block_t block) {
	if ([NSThread isMainThread]) {
		block();
	} else {
		dispatch_async(dispatch_get_main_queue(), block);
	}
}

void GodotHaptics::prepare() {
	run_on_main(^{
		if (selection_generator == nil) {
			selection_generator = [UISelectionFeedbackGenerator new];
		}
		[selection_generator prepare];
	});
}

void GodotHaptics::selection() {
	run_on_main(^{
		if (selection_generator == nil) {
			selection_generator = [UISelectionFeedbackGenerator new];
		}
		[selection_generator selectionChanged];
		// Готовим следующий тик заранее, иначе он запаздывает в быстрой серии.
		[selection_generator prepare];
	});
}

void GodotHaptics::impact(int strength) {
	if (strength < STRENGTH_LIGHT || strength > STRENGTH_RIGID) {
		strength = STRENGTH_MEDIUM;
	}
	UIImpactFeedbackStyle style = (UIImpactFeedbackStyle)strength;
	run_on_main(^{
		UIImpactFeedbackGenerator *generator = [[UIImpactFeedbackGenerator alloc] initWithStyle:style];
		[generator impactOccurred];
	});
}

GodotHaptics::GodotHaptics() {
	// Не трогаем UIKit в haptics_init(): конструктор может вызваться до старта UIApplication / не на main thread.
}

GodotHaptics::~GodotHaptics() {
	selection_generator = nil;
}
