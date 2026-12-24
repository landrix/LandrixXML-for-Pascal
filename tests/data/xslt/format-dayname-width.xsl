<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<!-- the name of the weekday with a maximum width of 2 and a smaller
     minimum: the longest form that fits (Mo, We, Fr); Saxon writes one
     letter for Monday, Wednesday and Friday (Saxon difference:
     dayname-max-width) -->
<xsl:output method="text"/>
<xsl:template match="/">
  <xsl:value-of select="for $i in 0 to 6 return format-date(xs:date('2026-03-02') + $i * xs:dayTimeDuration('P1D'), '[FNn,*-2]')" separator="|"/>
  <xsl:text>&#10;</xsl:text>
  <xsl:value-of select="for $i in 0 to 6 return format-date(xs:date('2026-03-02') + $i * xs:dayTimeDuration('P1D'), '[FN,1-2]')" separator="|"/>
</xsl:template>
</xsl:stylesheet>
