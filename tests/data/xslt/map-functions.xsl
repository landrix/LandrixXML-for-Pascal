<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:f="urn:f" exclude-result-prefixes="xs map f">
  <xsl:variable name="index" as="map(xs:string, element(i)+)"
    select="map:merge(//i ! map{string(@k): .}, map{'duplicates': 'combine'})"/>
  <xsl:function name="f:total" as="xs:integer">
    <xsl:param name="m" as="map(*)"/>
    <xsl:sequence select="sum(map:for-each($m, function($k, $v) { xs:integer(sum($v/@v)) }))"/>
  </xsl:function>
  <xsl:template match="/">
    <out>
      <xsl:for-each select="sort(map:keys($index))">
        <key name="{.}" count="{count($index(current()))}" sum="{sum(map:get($index, current())/@v)}"/>
      </xsl:for-each>
      <total><xsl:value-of select="f:total($index)"/></total>
      <size><xsl:value-of select="map:size(map:remove($index, ('a', 'z')))"/></size>
      <put><xsl:value-of select="map:contains(map:put($index, 'd', ()), 'd'), map:size($index)"/></put>
      <find><xsl:value-of select="map:find([$index, map{'a': 'x'}], 'a')?* ! string(if (. instance of node()) then @v else .)"/></find>
      <entry><xsl:value-of select="map:entry('k', 5)?k"/></entry>
      <xsl:apply-templates select="//i[map:contains($index, string(@k))][1]"/>
    </out>
  </xsl:template>
  <xsl:template match="i">
    <first><xsl:value-of select="map:get($index, string(@k))[1]/@v"/></first>
  </xsl:template>
</xsl:stylesheet>
