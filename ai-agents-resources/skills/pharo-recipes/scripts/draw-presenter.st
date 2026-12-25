"value: a class of Spec presenter, value: the extent of its window, value: a PNG file. Open it with Toplo without a screen, and draw it in the file.
Answer the application: its `windows` hold the presenter. Close it with `application windows copy do: [ :window | window delete ]`."
[ :presenterClass :extent :picturePath |
	| application window space file |
	application := SpApplication new.
	application useBackend: #Toplo.
	application backend host: BlHeadlessHost default.
	SpPresenter disableExtentRememberingDuring: [
		window := (application instantiate: presenterClass) asWindow.
		window initialExtent: extent; open ].
	space := window adapter widgetSpace.
	space settle.
	file := picturePath asFileReference.
	file ensureDelete.
	file binaryWriteStreamDo: [ :stream | PNGReadWriter putForm: space root exportAsForm onStream: stream ].
	application ]
