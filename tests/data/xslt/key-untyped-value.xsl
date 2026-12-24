<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="#all">
<!-- key() with an untyped value (a node, xs:untypedAtomic) against keys
     whose values are typed: the value is cast to the types of the values
     in the index, FORG0001 where a cast fails -->
<xsl:output method="text"/>
<xsl:variable name="doc"><r><i id="7" d="2026-01-02" n="1.50" b="true" t="10:00:00" h="0a"/><i id="08" d="2026-01-03" n="2" b="0" t="11:00:00" h="0B"/><i id="9" d="2026-01-04" n="1e0" b="1" t="12:00:00Z" h="0c"/></r></xsl:variable>
<xsl:variable name="doc2"><r><i id="7" d="2026-01-02" n="1.50"/><i id="x" d="2026-01-03" n="2"/></r></xsl:variable>
<xsl:key name="int" match="i" use="xs:integer(@id)"/>
<xsl:key name="none" match="nothing" use="xs:integer(@id)"/>
<xsl:key name="intdbl" match="i" use="if (@id = '9') then xs:double(@id) else xs:integer(@id)"/>
<xsl:key name="dbl" match="i" use="number(@id)"/>
<xsl:key name="flt" match="i" use="xs:float(@id)"/>
<xsl:key name="dec" match="i" use="xs:decimal(@id)"/>
<xsl:key name="bool" match="i" use="xs:boolean(@b)"/>
<xsl:key name="date" match="i" use="xs:date(@d)"/>
<xsl:key name="dt" match="i" use="xs:dateTime(concat(@d, 'T00:00:00'))"/>
<xsl:key name="time" match="i" use="xs:time(@t)"/>
<xsl:key name="gyear" match="i" use="xs:gYear(concat('200', xs:integer(@id)))"/>
<xsl:key name="dur" match="i" use="xs:dayTimeDuration(concat('PT', xs:integer(@id), 'H'))"/>
<xsl:key name="ymdur" match="i" use="xs:yearMonthDuration(concat('P', xs:integer(@id), 'M'))"/>
<xsl:key name="hex" match="i" use="xs:hexBinary(@h)"/>
<xsl:key name="fltn" match="i" use="xs:float(@n), xs:float('0.1')"/>
<xsl:key name="b64" match="i" use="xs:base64Binary(xs:hexBinary(@h))"/>
<xsl:key name="nan" match="i" use="number(@missing)"/>
<xsl:key name="inf" match="i" use="xs:double('INF'), number(@id)"/>
<xsl:key name="href" match="i" use="xs:anyURI(concat('http://x/%zz', @id))"/>
<xsl:key name="uri" match="i" use="xs:anyURI(@id)"/>
<xsl:key name="intstr" match="i" use="if (@id castable as xs:integer) then xs:integer(@id) else string(@id)"/>
<xsl:key name="intdate" match="i" use="if (@id castable as xs:integer) then xs:integer(@id) else xs:date(@d)"/>
<xsl:key name="seq" match="i" use="xs:integer(@id), string(@n)"/>
<xsl:key name="comp" match="i" use="xs:integer(@id), xs:date(@d)" composite="yes"/>
<xsl:key name="untyped" match="i" use="@id"/>
<xsl:template name="t">
  <xsl:param name="k"/>
  <xsl:param name="v"/>
  <xsl:param name="d" select="$doc"/>
  <xsl:value-of select="concat($k, ' [', string-join($v, '|'), ']: ')"/>
  <xsl:try>
    <xsl:value-of select="key($k, $v, $d)/@id" separator=","/>
    <xsl:catch><xsl:value-of select="'ERR', local-name-from-QName($err:code)"/></xsl:catch>
  </xsl:try>
  <xsl:text>&#10;</xsl:text>
</xsl:template>
<xsl:template name="u">
  <xsl:param name="k"/>
  <xsl:param name="v"/>
  <xsl:param name="d" select="$doc"/>
  <xsl:for-each select="$v">
    <xsl:call-template name="t"><xsl:with-param name="k" select="$k"/><xsl:with-param name="v" select="xs:untypedAtomic(.)"/><xsl:with-param name="d" select="$d"/></xsl:call-template>
  </xsl:for-each>
</xsl:template>
<xsl:template match="/">
  <xsl:for-each select="'int', 'none', 'intdbl', 'dbl', 'flt', 'dec', 'uri', 'untyped'">
    <xsl:call-template name="u"><xsl:with-param name="k" select="."/><xsl:with-param name="v" select="'07', '1e0', '9e0', '7.0', '7.5', '+7', ' 7 ', '', 'INF', 'NaN', 'x', '9', '7'"/></xsl:call-template>
  </xsl:for-each>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'bool'"/><xsl:with-param name="v" select="'true', '1', 'false', 'x', '0'"/></xsl:call-template>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'date'"/><xsl:with-param name="v" select="'2026-01-02', '2026-1-2', '7'"/></xsl:call-template>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'dt'"/><xsl:with-param name="v" select="'2026-01-02T00:00:00', '2026-01-02', 'x'"/></xsl:call-template>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'time'"/><xsl:with-param name="v" select="'10:00:00', '12:00:00Z', '13:00:00+01:00', '10:00', 'x'"/></xsl:call-template>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'gyear'"/><xsl:with-param name="v" select="'2007', '07', 'x'"/></xsl:call-template>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'dur'"/><xsl:with-param name="v" select="'PT7H', 'PT420M', 'P1Y', 'x'"/></xsl:call-template>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'ymdur'"/><xsl:with-param name="v" select="'P7M', 'P1Y', 'PT1H', 'P1Y1D', 'x'"/></xsl:call-template>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'hex'"/><xsl:with-param name="v" select="'0A', '0b', 'x'"/></xsl:call-template>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'seq'"/><xsl:with-param name="v" select="'07', 'x', '1.50', '2'"/></xsl:call-template>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'fltn'"/><xsl:with-param name="v" select="'1.5', '0.1', '2'"/></xsl:call-template>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'b64'"/><xsl:with-param name="v" select="'Cg==', 'x'"/></xsl:call-template>
  <xsl:for-each select="'intstr', 'intdate'">
    <xsl:variable name="k" select="."/>
    <xsl:call-template name="u"><xsl:with-param name="k" select="$k"/><xsl:with-param name="v" select="'07', 'x', '2026-01-02', '1.50', '2'"/></xsl:call-template>
    <xsl:call-template name="u"><xsl:with-param name="k" select="$k"/><xsl:with-param name="v" select="'07', 'x', '2026-01-03'"/><xsl:with-param name="d" select="$doc2"/></xsl:call-template>
  </xsl:for-each>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'nan'"/><xsl:with-param name="v" select="'A1', '7', 'NaN'"/></xsl:call-template>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'inf'"/><xsl:with-param name="v" select="'+INF', 'INF', '-INF', '7'"/></xsl:call-template>
  <xsl:call-template name="u"><xsl:with-param name="k" select="'href'"/><xsl:with-param name="v" select="'http://x/%zz7', '100%.pdf', '2026-01-03+01:00', 'Report: 100%.pdf'"/></xsl:call-template>
  <!-- nodes, several values, typed values -->
  <xsl:call-template name="t"><xsl:with-param name="k" select="'int'"/><xsl:with-param name="v" select="$doc/r/i[1]/@id"/></xsl:call-template>
  <xsl:call-template name="t"><xsl:with-param name="k" select="'int'"/><xsl:with-param name="v" select="$doc/r/i/@id"/></xsl:call-template>
  <xsl:call-template name="t"><xsl:with-param name="k" select="'int'"/><xsl:with-param name="v" select="$doc/r/i/@id, $doc/r/i[1]/@d"/></xsl:call-template>
  <xsl:call-template name="t"><xsl:with-param name="k" select="'int'"/><xsl:with-param name="v" select="'7'"/></xsl:call-template>
  <xsl:call-template name="t"><xsl:with-param name="k" select="'int'"/><xsl:with-param name="v" select="7.0"/></xsl:call-template>
  <xsl:call-template name="t"><xsl:with-param name="k" select="'date'"/><xsl:with-param name="v" select="$doc/r/i[2]/@d"/></xsl:call-template>
  <xsl:call-template name="t"><xsl:with-param name="k" select="'untyped'"/><xsl:with-param name="v" select="7"/></xsl:call-template>
  <!-- a composite key -->
  <xsl:call-template name="t"><xsl:with-param name="k" select="'comp'"/><xsl:with-param name="v" select="7, xs:date('2026-01-02')"/></xsl:call-template>
  <xsl:call-template name="t"><xsl:with-param name="k" select="'comp'"/><xsl:with-param name="v" select="$doc/r/i[1]/@id, $doc/r/i[1]/@d"/></xsl:call-template>
  <xsl:call-template name="t"><xsl:with-param name="k" select="'comp'"/><xsl:with-param name="v" select="7, $doc/r/i[1]/@d"/></xsl:call-template>
  <xsl:call-template name="t"><xsl:with-param name="k" select="'comp'"/><xsl:with-param name="v" select="xs:untypedAtomic('x'), xs:date('2026-01-02')"/></xsl:call-template>
</xsl:template>
</xsl:stylesheet>
