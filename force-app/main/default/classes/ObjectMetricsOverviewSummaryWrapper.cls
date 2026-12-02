/**
 * データボードの件数サマリ
 */
public with sharing class ObjectMetricsOverviewSummaryWrapper {

    // LWC に表示する順序付きの件数項目
    @AuraEnabled
    public List<ObjectMetricsOverviewItemWrapper> metrics { get; private set; }

    /**
     * 表示順の件数サマリの初期化
     *
     * @param metrics LWC に返す順序付き件数項目
     */
    public ObjectMetricsOverviewSummaryWrapper(List<ObjectMetricsOverviewItemWrapper> metrics) {
        // null 入力でも LWC へ空リストを返す
        this.metrics = metrics == null ? new List<ObjectMetricsOverviewItemWrapper>() : metrics;
    }
}