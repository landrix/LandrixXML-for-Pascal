<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<!-- format modifiers without a token or after another one, letters after a digit,
     roman numerals with a width, the calendar with a width, time zones with
     the modifier t, another separator or more digits -->
<xsl:output method="text"/>
<xsl:variable name="dates" select="'[Do]', '[Dx]', '[Dt]', '[D1w]', '[D01w]', '[D1t]', '[D01t]', '[D1to]', '[D1o]', '[Mo]', '[MNnt]', '[MIt]', '[Mwt]', '[Fo]', '[FNt]', '[Y1t]', '[Y01t]', '[Y0001x]', '[MI,4]', '[Mi,3]', '[MI,4-6]', '[YI,2-2]', '[YI,*-2]', '[YI,8]', '[Cn,*-3]', '[C,12]', '[C1t]', '[ENt]'"/>
<xsl:variable name="zones" select="'[Z00:00t]', '[Z01:01t]', '[Z0t]', '[Z0000t]', '[z01:01t]', '[z0t]', '[ZNt]', '[Z00:00t,6]', '[Z00000]', '[Z000000]', '[z00000]', '[Z000:00]', '[Z00.00]', '[Z00-00]', '[Z0.00t]', '[z00~00]'"/>
<xsl:template match="/">
  <xsl:for-each select="$dates">
    <xsl:variable name="p" select="'&lt;' || . || '&gt;'"/>
    <xsl:value-of select="., format-date(xs:date('2003-11-23'), $p), format-date(xs:date('2000-01-03'), $p)" separator=" "/>
    <xsl:text>&#10;</xsl:text>
  </xsl:for-each>
  <xsl:for-each select="$zones">
    <xsl:variable name="p" select="'&lt;' || . || '&gt;'"/>
    <xsl:value-of select="., format-time(xs:time('21:05:07+01:00'), $p), format-time(xs:time('21:05:07-05:30'), $p),
      format-time(xs:time('21:05:07Z'), $p), format-time(xs:time('21:05:07'), $p)" separator=" "/>
    <xsl:text>&#10;</xsl:text>
  </xsl:for-each>
  <xsl:value-of select="format-time(xs:time('09:05:07.12'), '[ho]|[mo]|[H01t]:[m01t]|[h1w]|[f1t]|[Pt]|[PNt]')"/>
</xsl:template>
</xsl:stylesheet>
