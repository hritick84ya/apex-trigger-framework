/** Everything a logger needs to know about one handler failure. */
public inherited sharing class TriggerFailure {
    public final String handlerClass;
    public final String sObjectName;
    public final String operation;
    public final List<Id> recordIds;
    public final String exceptionType;
    public final String message;
    public final String stackTrace;
    public final Boolean retryable;
    public final Id userId;

    public TriggerFailure(String handlerClass, TriggerContext ctx, Exception error, Boolean retryable) {
        this.handlerClass = handlerClass;
        this.sObjectName = ctx.sObjectName;
        this.operation = ctx.operation.name();
        this.recordIds = new List<Id>(ctx.recordIds());
        this.exceptionType = error.getTypeName();
        this.message = error.getMessage();
        this.stackTrace = error.getStackTraceString();
        this.retryable = retryable;
        this.userId = UserInfo.getUserId();
    }

    /** One line for loggers that take plain text. */
    public String summary() {
        return handlerClass + ' failed on ' + sObjectName + ' ' + operation + ' (' + recordIds.size() + ' records): ' +
            exceptionType + ': ' + message;
    }
}
