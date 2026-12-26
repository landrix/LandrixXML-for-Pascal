<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="#all">
  <xsl:output indent="yes"/>
  <!-- a long list extended several times from the same value: every value keeps its own items -->
  <xsl:function name="f:show"><xsl:param name="s"/><xsl:sequence select="string-join((count($s), subsequence($s, 38, 12)), ' ')"/></xsl:function>
  <xsl:function name="f:up" as="xs:integer*">
    <xsl:param name="list" as="xs:integer*"/><xsl:param name="n" as="xs:integer"/>
    <xsl:sequence select="if ($n = 0) then $list else f:up(($list, $n), $n - 1)"/>
  </xsl:function>
  <xsl:template match="/">
    <xsl:variable name="a" select="1 to 39, 'a'"/>
    <xsl:variable name="b" select="$a, 'b'"/>
    <xsl:variable name="c" select="$a, 'c', 'c'"/>
    <xsl:variable name="d" select="$b, 'd', count(($b, 'x', 'y')), 'd'"/>
    <xsl:variable name="e" select="$b, 'e', 'e'[. = 'f'], ($b, 'z')[42]"/>
    <xsl:variable name="g" select="$d, $d"/>
    <xsl:variable name="tree"><i/><i/></xsl:variable>
    <out>
      <a><xsl:value-of select="f:show($a)"/></a>
      <b><xsl:value-of select="f:show($b)"/></b>
      <c><xsl:value-of select="f:show($c)"/></c>
      <d><xsl:value-of select="f:show($d)"/></d>
      <e><xsl:value-of select="f:show($e)"/></e>
      <g><xsl:value-of select="count($g), $g[position() = (41 to 46, 85 to 88)]"/></g>
      <up><xsl:value-of select="count(f:up((), 100)), f:up((), 100)[position() = (1, 50, 100)], sum(f:up(1 to 50, 60))"/></up>
      <fold><xsl:value-of select="count(fold-left(1 to 500, (), function($s, $x) { if ($x mod 3 = 0) then $s else ($s, $x) }))"/></fold>
      <branches>
        <!-- two values made from every step of one list -->
        <xsl:variable name="steps" select="fold-left(1 to 60, [()], function($s, $x) { array:append($s, ($s(array:size($s)), $x)) })" xmlns:array="http://www.w3.org/2005/xpath-functions/array"/>
        <xsl:value-of select="for $i in (1, 33, 34, 40, 61) return (count(($steps($i), 'p')), count(($steps($i), 'q', 'r')), string(($steps($i), 's')[last()]))"/>
      </branches>
      <iterate>
        <xsl:iterate select="1 to 50">
          <xsl:param name="p" select="()"/>
          <xsl:param name="q" select="()"/>
          <xsl:on-completion><xsl:value-of select="count($p), sum($p), count($q), $q[position() = (1, 40, 60, 100)]"/></xsl:on-completion>
          <xsl:next-iteration>
            <xsl:with-param name="p" select="$p, ."/>
            <xsl:with-param name="q" select="$q, $p[last()], ."/>
          </xsl:next-iteration>
        </xsl:iterate>
      </iterate>
    </out>
  </xsl:template>
</xsl:stylesheet>
