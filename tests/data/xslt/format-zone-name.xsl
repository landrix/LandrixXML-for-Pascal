<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<!-- the time zone as a name without a place (the offset) and a width
     modifier on a time zone -->
<xsl:output method="text"/>
<xsl:variable name="pictures" select="'[ZN]', '[Zn]', '[ZNn]', '[Z,6-6]', '[Z0,6-6]', '[Z,1-2]', '[z,6-6]', '[ZN,*-3]', '[Z01:01,8]', '[Z,*-6]',
  '[Z,2-4]', '[Z0,1-1]', '[Z,8-10]', '[ZN,6-6]', '[z,*-4]', '[Z0,2]', '[zN]', '[Z,1-3]', '[Z,2-5]', '[Z,1]', '[Z,2]', '[zn]', '[zNn]', '[Z,*-*]'"/>
<xsl:template match="/">
  <xsl:for-each select="$pictures">
    <xsl:variable name="p" select="concat('&lt;', ., '&gt;')"/>
    <xsl:value-of select="., format-time(xs:time('21:05:07+01:00'), $p), format-time(xs:time('21:05:07+05:30'), $p), format-time(xs:time('21:05:07Z'), $p), format-time(xs:time('21:05:07-08:00'), $p), format-time(xs:time('21:05:07'), $p)" separator=" "/>
    <xsl:text>&#10;</xsl:text>
  </xsl:for-each>
</xsl:template>
</xsl:stylesheet>
