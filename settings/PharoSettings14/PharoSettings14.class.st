Class {
	#name : 'PharoSettings14',
	#superclass : 'PharoAbstractSettings',
	#category : 'PharoSettings14',
	#package : 'PharoSettings14'
}

{ #category : 'adding' }
PharoSettings14 class >> addDeleteButtonInPlaygroudPagesView [

	<script>
	(StPlaygroundPageSummaryPresenter >> #initializePresenters) ast link: (MetaLink new
			 metaObject: #receiver;
			 selector: #altInitializePresenters;
			 control: #instead)
]

{ #category : 'class initialization' }
PharoSettings14 class >> disableRefactoringPreviews [

	<script>
	{ #ReDuplicateClassDriver. #ReGenerateEqualAndHashDriver. #ReGeneratePrintOnDriver. #ReMoveMethodsToClassSideDriver. #ReRemoveClassDriver. #ReRemoveMethodDriver.
	#ReRemoveInstanceVariablesDriver. #ReRemoveSharedVariablesDriver. #ReRenameArgumentOrTemporaryDriver. #ReRenameInstanceVariableDriver.
	#ReRenameSharedVariableDriver. #ReRenameClassDriver } do: [ :class |
			self environment
				at: class
				ifPresent: [ :aClass | aClass shouldPreviewChanges: false ]
				ifAbsent: [ InformativeNotification signal: 'Missing class ' , class ] ]
]

{ #category : 'class initialization' }
PharoSettings14 class >> initFileBrowserSettings [

	<script>
	StFileSystemModel addBookmarkNamed: 'pharo' location: FileLocator preferences / 'pharo' iconName: #git.
	StFileSystemModel
		addBookmarkNamed: 'Proton drive'
		location: '/Users/cyril/Library/CloudStorage/ProtonDrive-cyril@ferlicot.fr' asFileReference
		iconName: #package
]

{ #category : 'class initialization' }
PharoSettings14 class >> initialize [

	self
		initFileBrowserSettings;
		disableRefactoringPreviews;
		stopLoggingServersToTranscript
]

{ #category : 'class initialization' }
PharoSettings14 class >> stopLoggingServersToTranscript [
	"The images of Moose 14 come with this log turned on, by Alexandrie. In Pharo 14 it cannot print a connection that was open during the save of the image, and this error stops an image without a screen when it starts."

	<script>
	ZnLogEvent stopLoggingToTranscript
]

{ #category : 'see class side' }
PharoSettings14 >> seeClassSide [ 
]
