-- captured_calc.vhd : Menghitung daftar bidak yang sudah dimakan beserta selisih materi
--   langsung dari keadaan papan (otomatis sinkron dengan undo, promosi, replay, dan reset).
--   Arsitektur FSM sekuensial 64 siklus dengan snapshot papan atomik dan pengemasan paralel
--   15 slot guna memenuhi timing setup 100 MHz (WNS >= 0) serta menekan pemakaian LUT/CARRY4.
--   cap_by_w : 15 slot x 3 bit (bit [3i+2:3i]) berisi bidak hitam yang dimakan Putih.
--   cap_by_b : 15 slot x 3 bit (bit [3i+2:3i]) berisi bidak putih yang dimakan Hitam.
--   Urutan prioritas ikon: Q(5), R(4), B(3), N(2), P(1), slot sisa = 0.
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.chess_pkg.all;

entity captured_calc is
    port (
        clk      : in  std_logic;
        board    : in  board_t;
        cap_by_w : out std_logic_vector(44 downto 0) := (others => '0');
        cap_by_b : out std_logic_vector(44 downto 0) := (others => '0');
        w_adv    : out unsigned(5 downto 0) := (others => '0');
        b_adv    : out unsigned(5 downto 0) := (others => '0')
    );
end captured_calc;

architecture rtl of captured_calc is
    type state_t is (S_LATCH, S_SCAN, S_COUNTS, S_PACK);
    signal st : state_t := S_LATCH;

    signal board_snap : board_t := INIT_BOARD;
    signal sq_idx     : integer range 0 to 63 := 0;

    signal wp, wn, wb, wr, wq : integer range 0 to 63 := 0;
    signal bp, bn, bb, br, bq : integer range 0 to 63 := 0;

    signal w_mat_r, b_mat_r : integer range 0 to 600 := 0;
    signal wt1_r, wt2_r, wt3_r, wt4_r, wt5_r : integer range 0 to 15 := 0;
    signal bt1_r, bt2_r, bt3_r, bt4_r, bt5_r : integer range 0 to 15 := 0;

    function max0(v : integer) return integer is
    begin
        if v > 0 then return v; else return 0; end if;
    end function;
begin
    process (clk)
        variable sq_p : piece_t;
        variable w_extra, b_extra : integer;
        variable wcq, wcr, wcb, wcn, wcp : integer;
        variable bcq, bcr, bcb, bcn, bcp : integer;
        variable diff : integer;
    begin
        if rising_edge(clk) then
            case st is
                when S_LATCH =>
                    board_snap <= board;
                    sq_idx     <= 0;
                    wp <= 0; wn <= 0; wb <= 0; wr <= 0; wq <= 0;
                    bp <= 0; bn <= 0; bb <= 0; br <= 0; bq <= 0;
                    st <= S_SCAN;

                when S_SCAN =>
                    sq_p := board_snap(sq_idx * 4 + 3 downto sq_idx * 4);
                    if sq_p(3) = '0' then
                        case sq_p(2 downto 0) is
                            when "001" => wp <= wp + 1;
                            when "010" => wn <= wn + 1;
                            when "011" => wb <= wb + 1;
                            when "100" => wr <= wr + 1;
                            when "101" => wq <= wq + 1;
                            when others => null;
                        end case;
                    else
                        case sq_p(2 downto 0) is
                            when "001" => bp <= bp + 1;
                            when "010" => bn <= bn + 1;
                            when "011" => bb <= bb + 1;
                            when "100" => br <= br + 1;
                            when "101" => bq <= bq + 1;
                            when others => null;
                        end case;
                    end if;

                    if sq_idx = 63 then
                        st <= S_COUNTS;
                    else
                        sq_idx <= sq_idx + 1;
                    end if;

                when S_COUNTS =>
                    w_mat_r <= wp + 3 * wn + 3 * wb + 5 * wr + 9 * wq;
                    b_mat_r <= bp + 3 * bn + 3 * bb + 5 * br + 9 * bq;

                    -- Bidak hitam yang hilang = dimakan Putih
                    w_extra := max0(bq - 1) + max0(br - 2) + max0(bb - 2) + max0(bn - 2);
                    wcq     := max0(1 - bq);
                    wcr     := max0(2 - br);
                    wcb     := max0(2 - bb);
                    wcn     := max0(2 - bn);
                    wcp     := max0(8 - bp - w_extra);
                    wt1_r   <= wcq;
                    wt2_r   <= wcq + wcr;
                    wt3_r   <= wcq + wcr + wcb;
                    wt4_r   <= wcq + wcr + wcb + wcn;
                    wt5_r   <= wcq + wcr + wcb + wcn + wcp;

                    -- Bidak putih yang hilang = dimakan Hitam
                    b_extra := max0(wq - 1) + max0(wr - 2) + max0(wb - 2) + max0(wn - 2);
                    bcq     := max0(1 - wq);
                    bcr     := max0(2 - wr);
                    bcb     := max0(2 - wb);
                    bcn     := max0(2 - wn);
                    bcp     := max0(8 - wp - b_extra);
                    bt1_r   <= bcq;
                    bt2_r   <= bcq + bcr;
                    bt3_r   <= bcq + bcr + bcb;
                    bt4_r   <= bcq + bcr + bcb + bcn;
                    bt5_r   <= bcq + bcr + bcb + bcn + bcp;

                    st <= S_PACK;

                when S_PACK =>
                    if w_mat_r > b_mat_r then
                        diff := w_mat_r - b_mat_r;
                        if diff > 39 then diff := 39; end if;
                        w_adv <= to_unsigned(diff, 6);
                        b_adv <= (others => '0');
                    elsif b_mat_r > w_mat_r then
                        diff := b_mat_r - w_mat_r;
                        if diff > 39 then diff := 39; end if;
                        b_adv <= to_unsigned(diff, 6);
                        w_adv <= (others => '0');
                    else
                        w_adv <= (others => '0');
                        b_adv <= (others => '0');
                    end if;

                    for s in 0 to 14 loop
                        if s < wt1_r then
                            cap_by_w(s * 3 + 2 downto s * 3) <= "101"; -- Ratu
                        elsif s < wt2_r then
                            cap_by_w(s * 3 + 2 downto s * 3) <= "100"; -- Benteng
                        elsif s < wt3_r then
                            cap_by_w(s * 3 + 2 downto s * 3) <= "011"; -- Gajah
                        elsif s < wt4_r then
                            cap_by_w(s * 3 + 2 downto s * 3) <= "010"; -- Kuda
                        elsif s < wt5_r then
                            cap_by_w(s * 3 + 2 downto s * 3) <= "001"; -- Pion
                        else
                            cap_by_w(s * 3 + 2 downto s * 3) <= "000"; -- Kosong
                        end if;

                        if s < bt1_r then
                            cap_by_b(s * 3 + 2 downto s * 3) <= "101"; -- Ratu
                        elsif s < bt2_r then
                            cap_by_b(s * 3 + 2 downto s * 3) <= "100"; -- Benteng
                        elsif s < bt3_r then
                            cap_by_b(s * 3 + 2 downto s * 3) <= "011"; -- Gajah
                        elsif s < bt4_r then
                            cap_by_b(s * 3 + 2 downto s * 3) <= "010"; -- Kuda
                        elsif s < bt5_r then
                            cap_by_b(s * 3 + 2 downto s * 3) <= "001"; -- Pion
                        else
                            cap_by_b(s * 3 + 2 downto s * 3) <= "000"; -- Kosong
                        end if;
                    end loop;

                    st <= S_LATCH;
            end case;
        end if;
    end process;
end rtl;
