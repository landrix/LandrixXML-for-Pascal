<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<!-- a width modifier on the am/pm component: a maximum below 4 leaves the
     dots out and cuts the letters to it -->
<xsl:output method="text"/>
<xsl:variable name="pictures" select="'[PN,*-2]', '[P,2-2]', '[PN,1-1]', '[Pn,1-1]', '[PN,*-3]', '[PN,3-3]', '[PN,*-4]', '[PN,*-5]',
  '[PNn,4-8]', '[PNn,4-4]', '[PNn,3-3]', '[PNn,2-2]', '[PNn,1-1]', '[PN,2]', '[PN,6]', '[P,6]', '[P,1]', '[PN,1-*]', '[P,*-*]',
  '[P,2-3]', '[P,5-6]', '[PN,6-8]', '[P,*-1]'"/>
<xsl:template match="/">
  <xsl:for-each select="$pictures">
    <xsl:value-of select="., format-time(xs:time('21:05:07'), concat('&lt;', ., '&gt;')), format-time(xs:time('09:05:07'), concat('&lt;', ., '&gt;')), format-dateTime(xs:dateTime('2026-03-02T00:00:00'), concat('&lt;', ., '&gt;'))" separator=" "/>
    <xsl:text>&#10;</xsl:text>
  </xsl:for-each>
</xsl:template>
</xsl:stylesheet>
