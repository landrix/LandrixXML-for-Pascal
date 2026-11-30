<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:fn="http://www.w3.org/2005/xpath-functions" exclude-result-prefixes="fn">
<!-- fn:analyze-string: the result tree copied, walked with templates and
     used in a variable -->
<xsl:template match="/">
  <out>
    <copy><xsl:copy-of select="analyze-string(doc/date, '(\d+)-(\d+)-(\d+)')"/></copy>
    <xsl:variable name="r" select="analyze-string(doc/text, '\w+')"/>
    <words><xsl:value-of select="$r/fn:match" separator="|"/></words>
    <walk><xsl:apply-templates select="$r/*"/></walk>
    <nested><xsl:copy-of select="analyze-string('xaby', '((a)(b))')/*"/></nested>
    <empty><xsl:copy-of select="analyze-string('', 'a')"/></empty>
    <count><xsl:value-of select="count(analyze-string(doc/text, 'o')//fn:match)"/></count>
  </out>
</xsl:template>
<xsl:template match="fn:match"><m><xsl:value-of select="upper-case(.)"/></m></xsl:template>
<xsl:template match="fn:non-match"><n><xsl:value-of select="string-length(.)"/></n></xsl:template>
</xsl:stylesheet>
