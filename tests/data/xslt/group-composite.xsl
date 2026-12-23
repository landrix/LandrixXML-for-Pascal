<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- xsl:for-each-group composite="yes" (XSLT 3.0 14.1): the whole value of group-by or
     group-adjacent is one grouping key and current-grouping-key() gives the sequence: the items in
     their order, a shorter and the empty key as keys of their own (a), the groups sorted by parts
     of the key (b), group-adjacent with any number of values instead of XTTE1100 (c), numbers by
     value whatever their type and NaN equal to NaN (d), an array as its members (e), the key a
     sequence constructor's sort key sees (f) -->
<xsl:template match="/"><out>
<a><xsl:for-each-group select="cities/city" group-by="@name, @country" composite="yes">
  <g key="{current-grouping-key()}" parts="{count(current-grouping-key())}" pop="{sum(current-group()/@pop)}"/>
</xsl:for-each-group></a>
<b><xsl:for-each-group select="cities/city" group-by="@name, @country" composite="true">
  <xsl:sort select="current-grouping-key()[2]"/>
  <xsl:sort select="current-grouping-key()[1]" order="descending"/>
  <g key="{string-join(current-grouping-key(), '/')}" n="{count(current-group())}" pos="{position()}/{last()}"/>
</xsl:for-each-group></b>
<c><xsl:for-each-group select="cities/city" group-adjacent="@country, 'x'" composite=" 1 ">
  <g key="{current-grouping-key()}" pop="{current-group()/@pop}"/>
</xsl:for-each-group></c>
<d><xsl:for-each-group select="cities/city" composite="yes"
    group-by="if (contains(@founded, '.')) then xs:decimal(@founded) else if (@founded castable as xs:integer)
      then xs:integer(@founded) else number(@founded), string(@country)">
  <g key="{current-grouping-key()}" pop="{current-group()/@pop}"/>
</xsl:for-each-group></d>
<e><xsl:for-each-group select="1 to 6" group-by="[. mod 2, . mod 3 = 0]" composite="yes">
  <g key="{current-grouping-key()}" items="{current-group()}"/>
</xsl:for-each-group></e>
<f><xsl:for-each-group select="cities/city[@country]" group-adjacent="@country, @name" composite="yes">
  <xsl:sort><xsl:value-of select="current-grouping-key()" separator="-"/></xsl:sort>
  <g key="{current-grouping-key()}" n="{count(current-group())}"/>
</xsl:for-each-group></f>
</out></xsl:template>
</xsl:stylesheet>
