extends Node
## Integration seam only. These are intentionally empty stubs: the demo loads
## no ad SDK, makes no network request, and displays no advertisement UI.
## A portal adapter can implement these methods later without changing gameplay.


func request_interstitial() -> void:
	# Intentionally empty stub; called between contracts.
	pass


@warning_ignore("unused_parameter")
func request_rewarded(id: String) -> void:
	# Intentionally empty stub; the report's clearly-labelled practice bonus is
	# granted locally and does not depend on an advertisement or a network call.
	pass
